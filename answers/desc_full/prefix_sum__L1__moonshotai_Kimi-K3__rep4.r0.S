    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
# Computes out[i] = a[0] + a[1] + ... + a[i].
# Uses AVX2 to process 4 elements per iteration; scalar loop for the tail.

prefix_sum:
    movq    %rdi, %rcx
    shrq    $2, %rcx                  # rcx = number of full 4-element blocks
    je      .Lscalar_init

    vpxor   %ymm1, %ymm1, %ymm1       # carry: running sum broadcast in every lane
    vpxor   %ymm3, %ymm3, %ymm3       # constant zero

.Lloop4:
    vmovdqu (%rsi), %ymm0             # [x0, x1, x2, x3]
    vpslldq $8, %ymm0, %ymm2          # [0, x0, 0, x2]
    vpaddq  %ymm2, %ymm0, %ymm0       # [x0, x0+x1, x2, x2+x3]
    vpermq  $0x55, %ymm0, %ymm2       # broadcast lane 1: [x0+x1, x0+x1, x0+x1, x0+x1]
    vpblendd $0xF0, %ymm2, %ymm3, %ymm2   # [0, 0, x0+x1, x0+x1]
    vpaddq  %ymm2, %ymm0, %ymm0       # [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
    vpaddq  %ymm1, %ymm0, %ymm0       # add running sum from previous blocks
    vmovdqu %ymm0, (%rdx)             # store 4 results
    vpermq  $0xFF, %ymm0, %ymm1       # new carry = broadcast lane 3

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lloop4

    vmovq   %xmm1, %rax               # extract scalar running sum
    vzeroupper
    jmp     .Ltail

.Lscalar_init:
    xorl    %eax, %eax                # s = 0

.Ltail:
    andq    $3, %rdi                  # remaining elements (n % 4)
    je      .Ldone
.Lloop1:
    addq    (%rsi), %rax              # s += a[i]
    movq    %rax, (%rdx)              # out[i] = s
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lloop1

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
