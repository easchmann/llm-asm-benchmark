/* scal.S - Scale a vector in place: x[i] *= a for i=0..n-1 */
    .text
    .globl scal
    .type scal, @function

scal:
    # Save scalar 'a' in xmm2 (we will clobber xmm0 later)
    vmovapd %xmm0, %xmm2

    # If n >= 4, use 4-wide AVX loop
    cmp $4, %rdi
    jl .Lremainder

    # Broadcast 'a' into all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # i = 0 (rax), limit = n-4 (rcx)
    xor %eax, %eax
    lea -4(%rdi), %rcx

.Lloop4:
    cmp %rcx, %rax
    jg .Lremainder
    vmovupd (%rsi,%rax,8), %ymm0   # load 4 doubles
    vmulpd %ymm1, %ymm0, %ymm0    # multiply by a
    vmovupd %ymm0, (%rsi,%rax,8)  # store back
    add $4, %rax
    jmp .Lloop4

.Lremainder:
    # Process remaining 0-3 elements (scalar loop)
    jmp .Ltest
.Lloop:
    vmovsd (%rsi,%rax,8), %xmm0   # load 1 double
    vmulsd %xmm2, %xmm0, %xmm0    # multiply by a (saved scalar)
    vmovsd %xmm0, (%rsi,%rax,8)   # store
    inc %rax
.Ltest:
    cmp %rdi, %rax
    jl .Lloop

    ret
.size scal, .-scal
