.text
.globl syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V calling convention for x86-64:
# rdi = n
# rsi = m
# xmm0 = alpha (float, passed in xmm register for double)
# xmm1 = beta
# rdx = C
# rcx = A

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    subq    $16, %rsp

    movq    %rdi, %r12         # n
    movq    %rsi, %r13         # m
    movq    %rdx, %r14         # C
    movq    %rcx, %r15         # A

    movsd   %xmm0, %xmm10      # alpha
    movsd   %xmm1, %xmm11      # beta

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
    vxorpd  %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1

    # k loop: process m elements, 2 at a time using SSE2
    movq    %r13, %rdx           # remaining = m
    movq    %rdx, %r8
    shrq    $1, %r8              # r8 = m >> 1 (number of 2-chunk iterations)

    testq   %r8, %r8
    je      .Ldot_remainder

.Ldot_main:
    movupd  (%rax), %xmm2
    movupd  (%rcx), %xmm3
    mulpd   %xmm2, %xmm3, %xmm4
    addpd   %xmm4, %xmm0, %xmm0
    addq    $16, %rax
    addq    $16, %rcx
    decq    %r8
    jnz     .Ldot_main

.Ldot_remainder:
    movq    %rdx, %rdx
    andq    $1, %rdx             # rdx = m & 1 (remaining element)
    testq   %rdx, %rdx
    je      .Ldot_sum

.Ldot_tail:
    movsd   (%rax), %xmm2
    movsd   (%rcx), %xmm3
    mulsd   %xmm2, %xmm3, %xmm4
    addsd   %xmm4, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jnz     .Ldot_tail

.Ldot_sum:
    # Sum the 2 lanes of xmm0
    # xmm0 = [s0, s1]
    shufpd  $1, %xmm0, %xmm0, %xmm1  # xmm1 = [s1, s1]
    addpd   %xmm0, %xmm1, %xmm1       # xmm1 = [s0+s1, s1+s1]
    movsd   %xmm1, %xmm1               # low 64 bits = total sum

    # Multiply by alpha
    mulsd   %xmm10, %xmm1, %xmm1

    # Update C[i][j] = beta * C[i][j] + alpha * dot
    # Index: i*n + j
    movq    %r12, %rax
    imulq   %rbx, %rax
    addq    %r11, %rax
    shlq    $3, %rax
    leaq    (%r14,%rax), %rax

    movsd   (%rax), %xmm5
    mulsd   %xmm11, %xmm5, %xmm5
    addsd   %xmm1, %xmm5, %xmm5
    movsd   %xmm5, (%rax)

    incq    %r11
    jmp     .Lj_loop

.Lnext_i:
    incq    %rbx
    jmp     .Li_loop

.Ldone:
    addq    $16, %rsp
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
