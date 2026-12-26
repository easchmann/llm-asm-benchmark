# void heat3d(long tsteps, long n, double *A, double *B)
#
# 3D heat stencil. Each time step is two half-steps (A -> B, then B -> A),
# i.e. 2*tsteps half-steps with source/destination roles swapped each time.
#
# Element (i,j,k) is at byte offset 8*((i*n + j)*n + k).
#
# Registers (args: tsteps=rdi, n=rsi, A=rdx, B=rcx):
#   rdi   half-step countdown (2*tsteps)
#   rsi   source array base, rcx destination array base (swapped every half-step)
#   r14   8n   (bytes per j-row),  r15 = 8n^2 (bytes per i-plane)
#   rdx   rows-left counter (n-2), set per half-step
#   rax   columns-left counter (n-2), set per row
#   r8    source center line (i,j,0..n-1)
#   r9    destination center line
#   rbx   line (i-1,j)   rbp: line (i+1,j)
#   r12   line (i,j-1)   r13: line (i,j+1)
#   r10   k index (in elements), r11 exclusive end of the current k loop
#   ymm15 broadcast of 0.125 (low lane xmm15 used by the scalar part)
#
# Per line:
#   vector part: k = 1,5,9,... while k < 1 + ((n-2) & ~3); each block covers
#   k..k+3, reads at most index n-1 (boundary, safe) and stores k..k+3 <= n-2.
#   scalar part: k while k < n-1, same op order as the C code:
#   (((0.125*d_i + 0.125*d_j) + 0.125*d_k) + centre), centre added last.

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    sal     $1, %rdi                # rdi = 2*tsteps half-steps
    mov     %rsi, %r14
    shl     $3, %r14                # r14 = 8n
    mov     %rsi, %r15
    imul    %rsi, %r15
    shl     $3, %r15                # r15 = 8n^2
    mov     %rdx, %rsi              # rsi = source (A), rcx = destination (B)
    vmovsd  .Leighth(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15     # ymm15 = 0.125 broadcast

.Lhalf:
    # center-line base for (i,j) = (1,1): offset 8*((1*n + 1)*n) = 8n^2 + 8n
    mov     %rsi, %r8
    add     %r15, %r8
    add     %r14, %r8               # r8 = source line (1,1,0)
    mov     %rcx, %r9
    add     %r15, %r9
    add     %r14, %r9               # r9 = destination line (1,1,0)
    lea     -16(%r14), %rdx
    shr     $3, %rdx                # rdx = n-2 rows

.Li:
    mov     %r14, %rax
    shr     $3, %rax
    sub     $2, %rax                # rax = n-2 columns

.Lj:
    # line pointers for the current source line (i, j)
    mov     %r8, %rbx
    sub     %r15, %rbx              # line (i-1, j)
    lea     (%r8, %r15), %rbp       # line (i+1, j)
    mov     %r8, %r12
    sub     %r14, %r12              # line (i, j-1)
    lea     (%r8, %r14), %r13       # line (i, j+1)

    # exclusive vector end: k < 1 + ((n-2) & ~3)
    mov     %r14, %r11
    sub     $16, %r11               # 8*(n-2)
    and     $-32, %r11              # 8*((n-2) & ~3)
    shr     $3, %r11                # (n-2) & ~3
    inc     %r11                    # 1 + (n-2) & ~3

    mov     $1, %r10                # k = 1
    cmp     %r11, %r10
    jae     .Lsc
.Lvec:
    # d_i = A[i+1] - 2A + A[i-1]
    vmovupd (%r8,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm1, %ymm1     # 2*centre
    vmovupd (%rbp,%r10,8), %ymm0
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0    # 0.125*d_i
    # d_j = A[j+1] - 2A + A[j-1]
    vmovupd (%r8,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm1, %ymm1
    vmovupd (%r13,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r12,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2    # 0.125*d_j
    vaddpd  %ymm2, %ymm0, %ymm0     # 0.125*d_i + 0.125*d_j
    # d_k = A[k+1] - 2A + A[k-1]
    vmovupd (%r8,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm1, %ymm1
    vmovupd 8(%r8,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd -8(%r8,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2    # 0.125*d_k
    vaddpd  %ymm2, %ymm0, %ymm0     # ... + 0.125*d_k
    # + centre, store 4 elements to the destination line
    vmovupd (%r8,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r10,8)

    add     $4, %r10
    cmp     %r11, %r10
    jb      .Lvec

.Lsc:
    # scalar tail: exclusive end k = n-1
    mov     %r14, %r11
    shr     $3, %r11                # n
    dec     %r11                    # n-1
.Lsl:
    cmp     %r11, %r10
    jae     .Lldone
    vmovsd  (%r8,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm1, %xmm1     # 2*centre
    vmovsd  (%rbp,%r10,8), %xmm0
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rbx,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    # 0.125*d_i
    vmovsd  (%r8,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm1, %xmm1
    vmovsd  (%r13,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r12,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2    # 0.125*d_j
    vaddsd  %xmm2, %xmm0, %xmm0     # 0.125*d_i + 0.125*d_j
    vmovsd  (%r8,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm1, %xmm1
    vmovsd  8(%r8,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  -8(%r8,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2    # 0.125*d_k
    vaddsd  %xmm2, %xmm0, %xmm0     # ... + 0.125*d_k
    vmovsd  (%r8,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # ... + centre
    vmovsd  %xmm0, (%r9,%r10,8)

    inc     %r10
    jmp     .Lsl

.Lldone:
    add     %r14, %r8               # next j: source line (i, j+1, 0)
    add     %r14, %r9               # next j: destination line (i, j+1, 0)
    dec     %rax
    jne     .Lj
    # after the j loop r8/r9 advanced by (n-2)*r14 from (i,1); adding
    # r15 - (n-2)*r14 = 2*r14 lands exactly on line (i+1, 1, 0)
    add     %r14, %r8
    add     %r14, %r8
    add     %r14, %r9
    add     %r14, %r9
    dec     %rdx
    jne     .Li

    # swap source and destination arrays (rax is 0 here, r10 free)
    mov     %rsi, %r10
    mov     %rcx, %rsi
    mov     %r10, %rcx
    dec     %rdi
    jne     .Lhalf

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align  8
.Leighth:
    .double 0.125

    .size   heat3d, .-heat3d
