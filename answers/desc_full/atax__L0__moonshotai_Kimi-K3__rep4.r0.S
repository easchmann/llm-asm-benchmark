    .text
    .globl atax
    .type atax, @function
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    movq    %rdx, %r11              # r11 = row pointer, starts at A
    movq    %rsi, %rdx
    andq    $-4, %rdx               # rdx = n & -4 (vector-loop bound)

    # ---- y[0..n) = 0.0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax              # j = 0
1:  cmpq    %rdx, %rax
    jge     2f
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     1b
2:  cmpq    %rsi, %rax              # scalar remainder
    jge     3f
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     2b

    # ---- outer loop over rows ----
3:  xorq    %r10, %r10              # i = 0
4:  cmpq    %rdi, %r10
    jge     9f

    # t = dot(A[i*n .. i*n+n), x[0..n))
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax              # j = 0
5:  cmpq    %rdx, %rax
    jge     6f
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     5b
6:                                  # horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
7:  cmpq    %rsi, %rax              # scalar remainder
    jge     8f
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     7b

    # tmp[i] = t;  y[j] += A[i*n+j] * t
8:  vmovsd  %xmm0, (%r9,%r10,8)
    vbroadcastsd %xmm0, %ymm2       # AVX2 broadcast of t
    xorq    %rax, %rax              # j = 0
10: cmpq    %rdx, %rax
    jge     11f
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     10b
11: cmpq    %rsi, %rax              # scalar remainder
    jge     12f
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     11b

12: leaq    (%r11,%rsi,8), %r11     # advance to next matrix row
    incq    %r10
    jmp     4b

9:  vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
