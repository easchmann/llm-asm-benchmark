/* dot product: double dot(long n, const double *x, const double *y) */
/* System V AMD64 ABI: n in rdi, x in rsi, y in rdx, result in xmm0 */

.section .text
.balign 16
.globl dot
.type dot, @function
dot:
    /* Clear vector accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0          # ymm0 = 0.0 (four partial sums)

    /* Prepare loop bounds: rax = n & -4 (largest multiple of 4 <= n) */
    mov     %rdi, %rax                   # rax = n
    and     $-4, %rax                    # rax = n & ~3

    /* Vector loop: process 4 doubles per iteration */
    xor     %rcx, %rcx                   # rcx = i = 0
    test    %rax, %rax
    jz      2f                           # if n < 4, skip vector loop

.align 16
1:  /* Load 4 doubles from x and y */
    vmovupd (%rsi,%rcx,8), %ymm1         # ymm1 = x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2         # ymm2 = y[i..i+3]

    /* Multiply and accumulate */
    vmulpd  %ymm2, %ymm1, %ymm1          # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0          # ymm0 += ymm1

    add     $4, %rcx                     # i += 4
    cmp     %rax, %rcx
    jl      1b                           # while i < n & -4

    /* Horizontal reduction of ymm0 -> xmm0 (low lane) */
2:  vextractf128 $1, %ymm0, %xmm1        # xmm1 = upper 128 bits of ymm0 (lanes 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0          # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0          # xmm0 = [s0+s2+s1+s3, s0+s2+s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0          # xmm0 = [sum, sum, sum, sum]

    /* Scalar cleanup loop for remaining n % 4 elements */
    cmp     %rdi, %rcx                   # compare i with n
    jge     4f                           # if i >= n, done

.align 4
3:  vmovsd  (%rsi,%rcx,8), %xmm1         # load x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1  # xmm1 = x[i] * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0          # accumulate into low lane of xmm0
    inc     %rcx                         # i++
    cmp     %rdi, %rcx
    jl      3b                           # while i < n

    /* Clean up upper YMM state, keep xmm0 intact */
4:  vzeroupper
    ret

.size dot, .-dot
