.globl scal
.type scal, @function

# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x

.text
scal:
    # Handle small n directly with scalar loop
    cmp $4, %rdi
    jl .Lscalar_loop          # if n < 4, use scalar

    # Broadcast a to all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Vectorized loop: process 4 at a time
    xor %eax, %eax            # i = 0
.Lvector_loop:
    # Check if enough elements remain for a vector iteration
    lea 4(%rax), %ecx         # i+4
    cmp %rdi, %rcx
    jg .Lvector_done          # if i+4 > n, not enough left

    # Load, multiply, store
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)

    add $4, %rax
    jmp .Lvector_loop

.Lvector_done:
    # Scalar loop for remaining elements (i = rax to n-1)
    mov %rax, %rcx            # start index = rax
    jmp .Lscalar_loop_check

.Lscalar_loop:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    inc %rcx

.Lscalar_loop_check:
    cmp %rdi, %rcx
    jl .Lscalar_loop          # continue if i < n

    vzeroupper
    ret

.size scal, .-scal
