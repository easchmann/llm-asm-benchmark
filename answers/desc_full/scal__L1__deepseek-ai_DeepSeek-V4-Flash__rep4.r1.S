.globl scal
.type scal, @function

# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x

.text
scal:
    # Check if we can use AVX (process 4 doubles at a time)
    cmp $4, %rdi
    jl .Lscalar_loop          # if n < 4, go straight to scalar

    # Broadcast a to all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Vectorized loop: process 4 at a time
    xor %eax, %eax            # i = 0
    xor %ecx, %ecx            # clear rcx (we'll use it for remaining)
.Lvector_loop:
    # Calculate remaining = n - i
    mov %rdi, %rcx
    sub %rax, %rcx
    cmp $4, %rcx
    jl .Lvector_done          # not enough left for vector

    # Load, multiply, store
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)

    add $4, %rax
    jmp .Lvector_loop

.Lvector_done:
    # Remaining elements: start scalar at current i (rax)
    mov %rax, %rcx            # i = rax
    jmp .Lscalar_loop_check

.Lscalar_loop:
    xor %ecx, %ecx            # i = 0 (start from beginning)
    jmp .Lscalar_loop_check

.Lscalar_loop_check:
    cmp %rdi, %rcx
    jge .Ldone              # if i >= n, done

    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rcx,8)

    inc %rcx
    jmp .Lscalar_loop_check

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
