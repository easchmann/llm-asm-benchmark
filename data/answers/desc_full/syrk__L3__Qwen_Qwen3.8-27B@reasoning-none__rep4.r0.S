.text
.globl syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, rdx = alpha, rcx = beta, r8 = C, r9 = A

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    subq    $16, %rsp

    movq    %rdi, %r12         # n
    movq    %rsi, %r13         # m
    movq    %r8,  %r14         # C
    movq    %r9,  %r15         # A

    movsd   %rdx, %xmm10       # alpha
    movsd   %rcx, %xmm11       # beta

    # Outer loop: i = 0 to n-1
    movq    $0, %rbx
.Li_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Inner loop: j = 0 to i
    movq    $0, %r11
.Lj_loop:
    cmpq    %rbx, %r11
    jg      .Lnext_i

    # Compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # A[i] base: A + i*m*8
    # A[j] base: A + j*m*8
    movq    %r15, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15,%rax), %rax   # rax = &A[i][0]

    movq    %r15, %rcx
    imulq   %r11, %rcx
    shlq    $3, %rcx
    leaq    (%r15,%rcx), %rcx   # rcx = &A[j][0]

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0

    # k loop: process m elements, 4 at a time
    movq    %r13, %rdx           # remaining = m
    movq    %rdx, %r8
    shrq    $2, %r8              # r8 = m >> 2 (number of 4-chunk AVX2 iterations)

    testq   %r8, %r8
    je      .Ldot_remainder

.Ldot_main:
    vmovupd (%rax), %ymm2
    vmovupd (%rcx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rax
    addq    $32, %rcx
    decq    %r8
    jnz     .Ldot_main

.Ldot_remainder:
    movq    %rdx, %rdx
    andq    $3, %rdx             # rdx = m & 3 (remaining elements)
    testq   %rdx, %rdx
    je      .Ldot_sum

.Ldot_tail:
    vmovsd  (%rax), %xmm2
    vmovsd  (%rcx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jnz     .Ldot_tail

.Ldot_sum:
    # Sum the 4 lanes of ymm0
    # ymm0 = [s0, s1, s2, s3]
    vmovd   %ymm0, %xmm2         # xmm2 = [s0, s1]
    vextractf128 $1, %ymm0, %xmm3  # xmm3 = [s2, s3]
    vaddpd  %xmm2, %xmm3, %xmm3   # xmm3 = [s0+s2, s1+s3]
    # Sum the two elements
    vshufpd $1, %xmm3, %xmm3, %xmm4  # xmm4 = [s1+s3, s1+s3]
    vaddpd  %xmm3, %xmm4, %xmm4       # xmm4 = [s0+s2+s1+s3, ...]
    vmovsd  %xmm4, %xmm4              # low 64 bits = total sum

    # Multiply by alpha
    vmulsd  %xmm10, %xmm4, %xmm4

    # Update C[i][j] = beta * C[i][j] + alpha * dot
    # Index: i*n + j
    movq    %r12, %rax
    imulq   %rbx, %rax
    addq    %r11, %rax
    shlq    $3, %rax
    leaq    (%r14,%rax), %rax

    vmovsd  (%rax), %xmm5
    vmulsd  %xmm11, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rax)

    incq    %r11
    jmp     .Lj_loop

.Lnext_i:
    incq    %rbx
    jmp     .Li_loop

.Ldone:
    addq    $16, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
