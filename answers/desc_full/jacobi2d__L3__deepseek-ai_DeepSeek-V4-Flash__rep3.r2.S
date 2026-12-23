    .text
    .globl jacobi2d
    .type jacobi2d, @function

/*
   Parameters:
   rdi = tsteps
   rsi = n
   rdx = A
   rcx = B

   For each time step:
       B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
       A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])
   for all interior elements (1 <= i,j <= n-2)
*/

.equ SCALE, 0.2

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15              # tsteps
    movq    %rsi, %r14              # n

    leaq    -1(%r14), %r13          # n-1
    leaq    -2(%r14), %r12          # n-2

    # scale factor 0.2 in each of 4 doubles
    vmovapd .Lscale(%rip), %ymm13

    xorq    %r10, %r10              # t = 0

.Ltloop:
    cmpq    %r15, %r10
    jge     .Ldone

    # ---------------- Update B from A ----------------
    movq    $1, %r8                 # i = 1
.Li_loop_B:
    cmpq    %r13, %r8
    jge     .Ldone_i_B

    # row offsets for i, i-1, i+1
    movq    %r8, %rax
    imulq   %r14, %rax              # i*n
    leaq    (%rdx,%rax,8), %r9      # A_current = A + i*n*8
    leaq    (%rcx,%rax,8), %r11     # B_current = B + i*n*8

    leaq    -1(%r8), %rbx
    imulq   %r14, %rbx
    leaq    (%rdx,%rbx,8), %rsi     # A_prev = A + (i-1)*n*8

    leaq    1(%r8), %rbx
    imulq   %r14, %rbx
    leaq    (%rdx,%rbx,8), %rdi     # A_next = A + (i+1)*n*8

    # j loop 1 .. n-2, vectorized by 4
    movq    $1, %rbp                # j = 1
.Lj_loop_B:
    leaq    4(%rbp), %rax
    cmpq    %r12, %rax
    jg      .Ltail_B

    # load 4 elements of A_current[j..j+3]
    vmovupd (%r9,%rbp,8), %ymm0     # A[i][j..j+3]
    vmovupd (%rsi,%rbp,8), %ymm1    # A[i-1][j..j+3]
    vmovupd (%rdi,%rbp,8), %ymm2    # A[i+1][j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    # left neighbor: A[i][j-1..j+2]
    leaq    -1(%rbp), %rax
    vmovupd (%r9,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # right neighbor: A[i][j+1..j+4]
    leaq    1(%rbp), %rax
    vmovupd (%r9,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rbp,8)

    addq    $4, %rbp
    jmp     .Lj_loop_B

.Ltail_B:
    # scalar tail (fewer than 4 elements remain)
.Lscalar_B:
    cmpq    %r12, %rbp
    jg      .Lnext_i_B

    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %rbp, %rax
    leaq    (%rdx,%rax,8), %rsi     # A[i][j]
    vmovsd  (%rsi), %xmm0
    vaddsd  -8(%rsi), %xmm0, %xmm0
    vaddsd  8(%rsi), %xmm0, %xmm0

    # A[i-1][j]
    leaq    -1(%r8), %rbx
    imulq   %r14, %rbx
    addq    %rbp, %rbx
    leaq    (%rdx,%rbx,8), %rsi
    vaddsd  (%rsi), %xmm0, %xmm0

    # A[i+1][j]
    leaq    1(%r8), %rbx
    imulq   %r14, %rbx
    addq    %rbp, %rbx
    leaq    (%rdx,%rbx,8), %rsi
    vaddsd  (%rsi), %xmm0, %xmm0

    vmulpd  .Lscale(%rip), %xmm0, %xmm0

    # store to B[i][j]
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %rbp, %rax
    leaq    (%rcx,%rax,8), %rsi
    vmovsd  %xmm0, (%rsi)

    incq    %rbp
    jmp     .Lscalar_B

.Lnext_i_B:
    incq    %r8
    jmp     .Li_loop_B
.Ldone_i_B:

    # ---------------- Update A from B ----------------
    movq    $1, %r8                 # i = 1
.Li_loop_A:
    cmpq    %r13, %r8
    jge     .Ldone_i_A

    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%rdx,%rax,8), %r9      # A_current = A + i*n*8
    leaq    (%rcx,%rax,8), %r11     # B_current = B + i*n*8

    leaq    -1(%r8), %rbx
    imulq   %r14, %rbx
    leaq    (%rcx,%rbx,8), %rsi     # B_prev

    leaq    1(%r8), %rbx
    imulq   %r14, %rbx
    leaq    (%rcx,%rbx,8), %rdi     # B_next

    movq    $1, %rbp                # j = 1
.Lj_loop_A:
    leaq    4(%rbp), %rax
    cmpq    %r12, %rax
    jg      .Ltail_A

    vmovupd (%r11,%rbp,8), %ymm0    # B[i][j..j+3]
    vmovupd (%rsi,%rbp,8), %ymm1    # B[i-1][j..j+3]
    vmovupd (%rdi,%rbp,8), %ymm2    # B[i+1][j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    leaq    -1(%rbp), %rax
    vmovupd (%r11,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    leaq    1(%rbp), %rax
    vmovupd (%r11,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rbp,8)

    addq    $4, %rbp
    jmp     .Lj_loop_A

.Ltail_A:
.Lscalar_A:
    cmpq    %r12, %rbp
    jg      .Lnext_i_A

    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %rbp, %rax
    leaq    (%rcx,%rax,8), %rsi
    vmovsd  (%rsi), %xmm0
    vaddsd  -8(%rsi), %xmm0, %xmm0
    vaddsd  8(%rsi), %xmm0, %xmm0

    leaq    -1(%r8), %rbx
    imulq   %r14, %rbx
    addq    %rbp, %rbx
    leaq    (%rcx,%rbx,8), %rsi
    vaddsd  (%rsi), %xmm0, %xmm0

    leaq    1(%r8), %rbx
    imulq   %r14, %rbx
    addq    %rbp, %rbx
    leaq    (%rcx,%rbx,8), %rsi
    vaddsd  (%rsi), %xmm0, %xmm0

    vmulpd  .Lscale(%rip), %xmm0, %xmm0

    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %rbp, %rax
    leaq    (%rdx,%rax,8), %rsi
    vmovsd  %xmm0, (%rsi)

    incq    %rbp
    jmp     .Lscalar_A

.Lnext_i_A:
    incq    %r8
    jmp     .Li_loop_A
.Ldone_i_A:

    incq    %r10
    jmp     .Ltloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 32
.Lscale:
    .double 0.2, 0.2, 0.2, 0.2
    .size jacobi2d, .-jacobi2d
