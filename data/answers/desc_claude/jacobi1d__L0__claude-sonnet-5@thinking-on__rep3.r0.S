    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone

    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rsi, %r9
    subq    $2, %r9          # r9 = n-2  (last valid index for the stencil loops)

    xorq    %r10, %r10       # t = 0

.Ltloop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # ---- first inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----
    movq    $1, %r11          # i = 1
.Linner1:
    cmpq    %r9, %r11
    jg      .Linner1_end

    movq    %r11, %rax
    decq    %rax
    movsd   (%rdx,%rax,8), %xmm0   # A[i-1]
    movsd   (%rdx,%r11,8), %xmm1   # A[i]
    addsd   %xmm1, %xmm0
    leaq    1(%r11), %rax
    movsd   (%rdx,%rax,8), %xmm1   # A[i+1]
    addsd   %xmm1, %xmm0
    divsd   .LC3(%rip), %xmm0
    movsd   %xmm0, (%rcx,%r11,8)

    incq    %r11
    jmp     .Linner1
.Linner1_end:

    # ---- second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----
    movq    $1, %r11          # i = 1
.Linner2:
    cmpq    %r9, %r11
    jg      .Linner2_end

    movq    %r11, %rax
    decq    %rax
    movsd   (%rcx,%rax,8), %xmm0   # B[i-1]
    movsd   (%rcx,%r11,8), %xmm1   # B[i]
    addsd   %xmm1, %xmm0
    leaq    1(%r11), %rax
    movsd   (%rcx,%rax,8), %xmm1   # B[i+1]
    addsd   %xmm1, %xmm0
    divsd   .LC3(%rip), %xmm0
    movsd   %xmm0, (%rdx,%r11,8)

    incq    %r11
    jmp     .Linner2
.Linner2_end:

    incq    %r10
    jmp     .Ltloop

.Ldone:
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0
