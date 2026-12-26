# void heat3d(long tsteps, long n, double *A, double *B)
#
# 3D heat stencil, tsteps time steps. Each time step is two half-steps
# (A -> B, then B -> A), so 2*tsteps half-steps are executed with the
# source/destination roles swapped after every half-step.
#
# Element (i,j,k) of an n*n*n array is at byte offset 8*((i*n + j)*n + k).
#
# Registers (System V args: tsteps=rdi, n=rsi, A=rdx, B=rcx):
#   rdi   half-step countdown (2*tsteps)
#   rdx   source array, rcx destination array (swapped every half-step)
#   rsi   dst - src (byte difference, for storing through the moving cursor)
#   r14   8n   (row stride in bytes)
#   r15   8n^2 (plane stride in bytes)
#   r13   rows-left countdown (n-2)
#   rax   cursor: center element (i,j,k)
#   rbx   cursor: (i-1,j,k)      rbp: (i+1,j,k)
#   r10   cursor: (i,j-1,k)      r11: (i,j+1,k)
#   r8    lines-left countdown in current row (n-2)
#   r9    scratch: vector-part end marker, then scalar-part end marker
#   ymm15 0.125 broadcast
#
# Within one line the five cursors advance in lockstep (32 bytes per
# vector iteration, 8 per scalar iteration), so all neighbor accesses
# are plain base(+small disp) or base+index forms; only positive or
# small negative displacements are needed, valid for any n.
#
# Per half-step the cursor grid is moved by +8n per column step and by
# +16n extra per row wrap (from (i, n-1) to (i+1, 1) is 3n elements,
# of which 8n is already applied). Loop bounds (n-2 per row / column)
# are recovered from r14: (8n - 16) >> 3 = n - 2.

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbx
    push    %rbp
    push    %r13
    push    %r14
    push    %r15

    add     %rdi, %rdi              # 2 * tsteps half-steps
    mov     %rsi, %r14
    shl     $3, %r14                # r14 = 8n
    mov     %rsi, %r15
    imul    %rsi, %r15
    shl     $3, %r15                # r15 = 8n^2
    vmovupd .Leighth(%rip), %ymm15  # ymm15 = 0.125 broadcast

.Lhalf:
    # store addressing: B element = A cursor + (B - A)
    mov     %rcx, %rsi
    sub     %rdx, %rsi              # rsi = dst - src

    # cursors at (row, col, k) = (0,1,1), (1,1,1), (2,1,1), (1,0,1), (1,2,1)
    lea     8(%rdx, %r14), %rbx     # i-1 line, k = 1
    lea     (%rbx, %r15), %rax      # center line, k = 1
    lea     (%rax, %r15), %rbp      # i+1 line
    lea     (%rax, %r14), %r11      # j+1 line
    mov     %rax, %r10
    sub     %r14, %r10
    sub     %r14, %r10              # j-1 line

    lea     -16(%r14), %r8
    shr     $3, %r8                 # r8 = n - 2 (columns)
    lea     -16(%r14), %r13
    shr     $3, %r13                # r13 = n - 2 (rows)

.Ljrow:
    # ---- vector part: k = 1,5,9,... up to (n-2) & ~3 ------------------
    mov     %r14, %r9
    sub     $16, %r9
    and     $-32, %r9               # 8 * ((n-2) & ~3)
    lea     (%rax, %r9), %r9        # exclusive end of vector centers
    cmp     %r9, %rax
    jae     .Lsc
.Lvloop:
    # 0.125 * (A[i+1] - 2A + A[i-1])
    vmovupd (%rax, %r15), %ymm0
    vmovupd (%rax), %ymm1
    vaddpd  %ymm1, %ymm1, %ymm1     # 2A
    vsubpd  %ymm1, %ymm0, %ymm0     # A[i+1] - 2A
    vmovupd (%rbx), %ymm1           # A[i-1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    # 0.125 * (A[j+1] - 2A + A[j-1])
    vmovupd (%r11), %ymm2
    vmovupd (%rax), %ymm1
    vaddpd  %ymm1, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r10), %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    # 0.125 * (A[k+1] - 2A + A[k-1])
    vmovupd 8(%rax), %ymm2
    vmovupd (%rax), %ymm1
    vaddpd  %ymm1, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd -8(%rax), %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    # + A[i,j,k]
    vmovupd (%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax, %rsi)

    add     $32, %rax
    add     $32, %rbx
    add     $32, %rbp
    add     $32, %r10
    add     $32, %r11
    cmp     %r9, %rax
    jb      .Lvloop

.Lsc:
    # ---- scalar tail: remaining k while k < n-1 ----------------------
    lea     (%rax, %r14), %r9
    sub     $16, %r9                # line start + 8n - 8: exclusive end
.Lsloop:
    cmp     %r9, %rax
    jae     .Lldone
    vmovsd  (%rax, %r15), %xmm0
    vmovsd  (%rax), %xmm1
    vaddsd  %xmm1, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rbx), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  (%r11), %xmm2
    vmovsd  (%rax), %xmm1
    vaddsd  %xmm1, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r10), %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  8(%rax), %xmm2
    vmovsd  (%rax), %xmm1
    vaddsd  %xmm1, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  -8(%rax), %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax, %rsi)

    add     $8, %rax
    add     $8, %rbx
    add     $8, %rbp
    add     $8, %r10
    add     $8, %r11
    cmp     %r9, %rax
    jb      .Lsloop

.Lldone:
    # advance all cursors one column (j+1)
    add     %r14, %rax
    add     %r14, %rbx
    add     %r14, %rbp
    add     %r14, %r10
    add     %r14, %r11
    dec     %r8
    jnz     .Ljrow

    # row done; more rows?
    dec     %r13
    jz      .Lswp
    # jump from (i, n-1) to (i+1, 1): extra 2n elements = 16n bytes
    lea     (%r14, %r14), %r9
    add     %r9, %rax
    add     %r9, %rbx
    add     %r9, %rbp
    add     %r9, %r10
    add     %r9, %r11
    lea     -16(%r14), %r8
    shr     $3, %r8
    jmp     .Ljrow

.Lswp:
    # swap source and destination roles
    mov     %rdx, %r9
    mov     %rcx, %rdx
    mov     %r9, %rcx
    dec     %rdi
    jnz     .Lhalf

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

    .section .rodata
    .align 32
.Leighth:
    .double 0.125, 0.125, 0.125, 0.125
