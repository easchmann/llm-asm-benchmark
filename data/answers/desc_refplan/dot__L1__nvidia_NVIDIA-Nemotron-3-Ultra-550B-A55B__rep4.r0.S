.section .text
.globl dot
.type dot, @function

dot:
    /* Clear vector accumulator (4 doubles) */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* rax = n & -4 (largest multiple of 4 <= n) */
    mov     %rdi, %rax
    and     $-4, %rax

    /* rcx = element index i */
    xor     %rcx, %rcx

    /* Vector loop: process 4 elements per iteration */
    test    %rax, %rax
    jz      .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1          # load x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1   # multiply by y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0           # accumulate
    add     $4, %rcx
    cmp     %rax, %rcx
    jl      .Lvector_loop

/* Horizontal reduction of ymm0 to scalar in xmm0 */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1         # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0           # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0           # sum the two lanes

/* Scalar loop: process remaining n % 4 elements */
.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1          # load x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1   # multiply by y[i]
    vaddsd  %xmm1, %xmm0, %xmm0           # accumulate
    inc     %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
