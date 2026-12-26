.globl scal
.type scal, @function

# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x

.text
scal:
    # Broadcast a to all lanes of ymm1 (we'll use ymm1 as the multiplier)
    vbroadcastsd %xmm0, %ymm1

    # Handle small n directly with scalar loop
    cmp $4, %rdi
    jl .Lscalar_loop          # if n < 4, use scalar

    # Vectorized loop: process 4 at a time
    xor %rax, %rax            # i = 0 (64-bit)

.Lvector_loop:
    # Check if enough elements remain for a vector iteration
    lea 4(%rax), %rcx         # i+4
    cmp %rdi, %rcx
    jg .Lvector_done          # if i+4 > n, not enough left

    # Load, multiply, store
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)

    add $4, %rax
    jmp .Lvector_loop

.Lvector_done:
    # Fall through to scalar loop for remaining elements (i = rax to n-1)
    mov %rax, %rcx            # start index = rax

.Lscalar_loop_check:
    cmp %rdi, %rcx
    jge .Ldone                # if i >= n, done

.Lscalar_loop:
    movsd (%rsi,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2        # multiply by a (still in xmm0)
    movsd %xmm2, (%rsi,%rcx,8)
    inc %rcx
    cmp %rdi, %rcx
    jl .Lscalar_loop          # continue if i < n

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
