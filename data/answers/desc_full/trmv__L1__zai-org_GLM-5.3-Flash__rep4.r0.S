# void trmv(long n, const double *L, const double *x, double *y)
# Computes y[i] = sum_{j=0..i} L[i][j] * x[j], lower-triangular row-major L.
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX (no AVX-512, no calls).

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp                  # keep stack aligned

    mov  %rdi, %r12                # r12 = n
    mov  %rsi, %r13                # r13 = L
    mov  %rdx, %r14                # r14 = x
    mov  %rcx, %r15                # r15 = y
    xor  %ebp, %ebp                # rbp = i = 0

.Lrow_loop:
    # rbx = &L[i*n]  (row pointer, doubles -> scale index by 8)
    mov  %rbp, %rax
    imul %r12, %rax                # rax = i * n
    lea  (%r13,%rax,8), %rbx       # rbx = L + i*n*8

    lea  1(%rbp), %rcx             # rcx = m = i + 1 (elements to process)

    vxorpd %ymm0, %ymm0, %ymm0     # ymm0 = vector accumulator
    vxorpd %xmm4, %xmm4, %xmm4     # xmm4 = scalar tail accumulator

    mov  %r14, %rdx                # rdx = running x pointer
    mov  %rcx, %rax
    shr  $2, %rax                  # rax = number of 4-wide blocks
    test %rax, %rax
    je   .Ltail

.Lvec_loop:
    vmovupd (%rdx), %ymm1          # x[j..j+3]
    vmovupd (%rbx), %ymm2          # L[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0    # acc += L*x
    add  $32, %rdx
    add  $32, %rbx
    dec  %rax
    jne  .Lvec_loop

.Ltail:
    mov  %rcx, %rax
    and  $3, %rax                  # remaining elements (m mod 4)
    je   .Lstore

.Lscal_loop:
    vmovsd (%rdx), %xmm1           # x[j]
    vmulsd (%rbx), %xmm1, %xmm1    # L[i][j] * x[j]
    vaddsd %xmm1, %xmm4, %xmm4     # tail accumulator
    add  $8, %rdx
    add  $8, %rbx
    dec  %rax
    jne  .Lscal_loop

.Lstore:
    # horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0   # lanes 0,1 now hold partial sums
    vunpckhpd %xmm0, %xmm0, %xmm2  # high lane into low
    vaddsd   %xmm2, %xmm0, %xmm0
    vaddsd   %xmm4, %xmm0, %xmm0   # add scalar tail sum
    vmovsd   %xmm0, (%r15,%rbp,8)  # y[i] = result

    inc  %rbp
    cmp  %r12, %rbp
    jb   .Lrow_loop

    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size trmv, .-trmv
