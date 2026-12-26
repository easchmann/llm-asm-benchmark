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
#   r14   8n   (bytes per j-row)
#   r15   8n^2 (bytes per i-plane)
#   rdx   rows-left counter (n-2), set per half-step
#   rax   columns-left counter (n-2), set per row
#   r8    source center line (i,j,0..n-1)
#   r9    destination center line
#   rbx   line (i-1,j)   rbp: line (i+1,j)
#   r12   line (i,j-1)   r13: line (i,j+1)
#   r10   k index (in elements), r11 exclusive end of current k loop
#   ymm15 unused (all ymm constants are read from .rodata via rip-relative
#         memory operands so no callee-saved ymm register is touched)
#
# Per line:
#   vector part: k = 1,5,9,... while k < 1 + ((n-2) & ~3) ; each block covers
#   k..k+3, needs k+4 <= n-1 and stores k..k+3 <= n-2.
#   scalar part: k = ... while k < n-1 (k <= n-2), same op order as the C code:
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

    sal     $1, %rdi                # 2 * tsteps half-steps
    mov     %rsi, %r14
    shl     $3, %r14                # r14 = 8n
    mov     %rsi, %r15
    imul    %rsi, %r15
    shl     $3, %r15                # r15 = 8n^2
    mov     %rdx, %rsi              # rsi = source (A), rcx = destination (B)

.Lhalf:
    # center-line base for (i,j) = (1,1): offset 8*((1*n + 1)*n) = 8n^2 + 8n
    mov     %rsi, %r8
    lea     (%r8, %r15), %r8
    add     %r14, %r8               # r8 = src line (1,1,0)
    mov     %rcx, %r9
    lea     (%r9, %r15), %r9
    add     %r14, %r9               # r9 = dst line (1,1,0)
    lea     -16(%r14), %rdx
    shr     $3, %rdx                # rdx = n - 2 rows

.Li:
    lea     -16(%r14), %rax
    shr     $3, %rax                # rax = n - 2 columns

.Lj:
    # line pointers for current (i, j)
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
    shr     $3, %r11
    inc     %r11

    mov     $1, %r10                # k = 1
    cmp     %r11, %r10
    jae     .Lsc
.Lvec:
    # d_i = A[i+1] - 2A + A[i-1]
    vmovupd (%r8,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm1, %ymm1     # 2*centre
    vmovupd (%rbp,%r10,8), %ymm0    # A[i+1..i+4]
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r10,8), %ymm1    # A[i-1..i+2]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  .Leighth(%rip), %ymm0, %ymm0
    # d_j = A[j+1] - 2A + A[j-1]
    vmovupd (%r8,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm1, %ymm1
    vmovupd (%r13,%r10,8), %ymm2    # A[j+1..j+4]
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r12,%r10,8), %ymm1    # A[j-1..j+2]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmulpd  .Leighth(%rip), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    # d_k = A[k+1] - 2A + A[k-1]
    vmovupd (%r8,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm1, %ymm1
    vmovupd 8(%r8,%r10,8), %ymm2    # A[k+1..k+4]
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd -8(%r8,%r10,8), %ymm1   # A[k-1..k+2]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmulpd  .Leighth(%rip), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    # + centre, store 4 elements to dst line
    vmovupd (%r8,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r10,8)

    add     $4, %r10
    cmp     %r11, %r10
    jb      .Lvec

.Lsc:
    # scalar tail: k < n-1 (exclusive end at k = n-1)
    mov     %r14, %r11
    shr     $3, %r11
    dec     %r11
.Lsl:
    cmp     %r11, %r10
    jae     .Lldone
    vmovsd  (%r8,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm1, %xmm1
    vmovsd  (%rbp,%r10,8), %xmm0
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rbx,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  .Leighth(%rip), %xmm0, %xmm0
    vmovsd  (%r8,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm1, %xmm1
    vmovsd  (%r13,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r12,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  .Leighth(%rip), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r8,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm1, %xmm1
    vmovsd  8(%r8,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  -8(%r8,%r10,8), %xmm2nd1(%rip)
    .Lskip1:
.Lldone_marker:
    # (placeholder removed below)
.Lldone_real:
    nop
