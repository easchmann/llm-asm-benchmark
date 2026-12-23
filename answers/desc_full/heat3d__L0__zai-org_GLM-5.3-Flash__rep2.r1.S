# heat3d - 3D heat equation stencil, two timesteps per outer iteration.
#
# void heat3d(long tsteps, long n, double *A, double *B)
#   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
#
# Element (i,j,k) is at ((i*n)+j)*n+k.  Interior (1<=i,j,k<=n-2) is updated;
# boundaries are left untouched.  The arithmetic exactly mirrors the C order:
#   t1 = 0.125*((A[i+1]-2c) + A[i-1])
#   t2 = 0.125*((A[j+1]-2c) + A[j-1])
#   t3 = 0.125*((A[k+1]-2c) + A[k-1])
#   dst = ((t1+t2)+t3) + c
# Register map (inside STENCIL):
#   %r14 = A, %r15 = B, %r12 = 8n, %r13 = 8n^2, %rdi = tsteps
#   %rcx = dst row ptr, %r8 = src row ptr (i,j)
#   %rsi = row (i+1,j), %rdx = row (i-1,j), %rax = row (i,j+1), %rbp = row (i,j-1)
#   %r9 = i counter, %rbx = j counter, %r10 = k byte offset, %r11 = limit
#   %ymm0 = c, %ymm2 = 2c, %ymm1/%ymm3 = temporaries, %ymm8 = 0.125 broadcast

    .text
    .globl  heat3d
    .type   heat3d, @function

.macro STENCIL dstreg, srcreg
    # point rows at (1,1)
    movq    \dstreg, %rcx
    addq    %r13, %rcx
    addq    %r12, %rcx
    movq    \srcreg, %r8
    addq    %r13, %r8
    addq    %r12, %r8
    # %r9 = n-2  (number of i iterations)
    movq    %r12, %r9
    shrq    $3, %r9
    subq    $2, %r9
1:                                   # --- i loop ---
    movq    %r12, %rbx
    shrq    $3, %rbx
    subq    $2, %rbx                 # %rbx = n-2  (number of j iterations)
2:                                   # --- j loop ---
    movq    $8, %r10                 # k byte offset (k=1)
    leaq    -40(%r12), %r11          # vector limit: last k_group start <= n-5
    leaq    (%r8,%r13), %rsi         # row (i+1,j)
    movq    %r8, %rdx
    subq    %r13, %rdx               # row (i-1,j)
    leaq    (%r8,%r12), %rax         # row (i,j+1)
    movq    %r8, %rbp
    subq    %r12, %rbp               # row (i,j-1)
3:                                   # --- k loop, 4 doubles at a time ---
    cmpq    %r11, %r10
    jg      4f
    vmovupd (%r8,%r10), %ymm0        # c
    vaddpd  %ymm0, %ymm0, %ymm2      # 2c
    vmovupd (%rsi,%r10), %ymm1       # A(i+1)
    vsubpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rdx,%r10), %ymm1, %ymm1 # + A(i-1)
    vmulpd  %ymm8, %ymm1, %ymm1      # t1
    vmovupd (%rax,%r10), %ymm3       # A(j+1)
    vsubpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rbp,%r10), %ymm3, %ymm3 # + A(j-1)
    vmulpd  %ymm8, %ymm3, %ymm3      # t2
    vaddpd  %ymm3, %ymm1, %ymm1      # t1+t2
    vmovupd 8(%r8,%r10), %ymm3       # A(k+1)
    vsubpd  %ymm2, %ymm3, %ymm3
    vaddpd  -8(%r8,%r10), %ymm3, %ymm3 # + A(k-1)
    vmulpd  %ymm8, %ymm3, %ymm3      # t3
    vaddpd  %ymm3, %ymm1, %ymm1      # (t1+t2)+t3
    vaddpd  %ymm0, %ymm1, %ymm1      # + c
    vmovupd %ymm1, (%rcx,%r10)
    addq    $32, %r10
    jmp     3b
4:
    leaq    -16(%r12), %r11          # tail limit: last interior k = n-2
5:                                   # --- scalar remainder (0..3 elements) ---
    cmpq    %r11, %r10
    jg      6f
    vmovsd  (%r8,%r10), %xmm0        # c
    vaddsd  %xmm0, %xmm0, %xmm2      # 2c
    vmovsd  (%rsi,%r10), %xmm1       # A(i+1)
    vsubsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rdx,%r10), %xmm1, %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1
    vmovsd  (%rax,%r10), %xmm3       # A(j+1)
    vsubsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rbp,%r10), %xmm3, %xmm3
    vmulsd  %xmm8, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  8(%r8,%r10), %xmm3       # A(k+1)
    vsubsd  %xmm2, %xmm3, %xmm3
    vaddsd  -8(%r8,%r10), %xmm3, %xmm3
    vmulsd  %xmm8, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%r10)
    addq    $8, %r10
    jmp     5b
6:
    addq    %r12, %r8
    addq    %r12, %rcx
    decq    %rbx
    jnz     2b
    # advance one i-iteration: rows are at (i,n-1); +2*(8n) -> (i+1,1)
    addq    %r12, %r8
    addq    %r12, %r8
    addq    %r12, %rcx
    addq    %r12, %rcx
    decq    %r9
    jnz     1b
.endm

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r14               # A
    movq    %rcx, %r15               # B

    movq    %rsi, %r12
    shlq    $3, %r12                 # %r12 = 8*n
    movq    %rsi, %rax
    imulq   %r12, %rax
    movq    %rax, %r13               # %r13 = 8*n*n

    movabsq $0x3fc0000000000000, %rax # 0.125
    movq    %rax, %xmm8
    vbroadcastsd %xmm8, %ymm8

.Louter:
    STENCIL %r15, %r14               # B = stencil(A)
    STENCIL %r14, %r15               # A = stencil(B)
    decq    %rdi
    jnz     .Louter

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   heat3d, .-heat3d
