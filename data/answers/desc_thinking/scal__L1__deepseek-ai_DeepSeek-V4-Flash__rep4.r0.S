.globl scal
.text
scal:
    # System V ABI: rdi = n, xmm0 = a, rsi = x
    # Check for small n or handle vectorization

    cmp $8, %rdi
    jl  .Lscalar_loop    # If n < 8, do scalar loop

    # Copy n for later use (we'll need it for remainder)
    mov %rdi, %r8

    # Vectorized main loop using AVX (4 doubles per iteration)
    xor %ecx, %ecx       # i = 0
    vbroadcastsd %xmm0, %ymm1   # ymm1 = [a, a, a, a]

.Lvector_loop:
    # Check if at least 4 elements remain
    cmp $4, %r8
    jl  .Lremaining_after_vector

    # Load 4 doubles from x[i..i+3]
    vmovupd (%rsi,%rcx,8), %ymm0
    # Multiply by a
    vmulpd %ymm1, %ymm0, %ymm0
    # Store back
    vmovupd %ymm0, (%rsi,%rcx,8)

    # i += 4, n_remain -= 4
    add $4, %ecx
    sub $4, %r8d
    jmp .Lvector_loop

.Lremaining_after_vector:
    # Handle remaining elements (0 to 3)
    test %r8d, %r8d
    jz  .Ldone

.Lscalar_loop:
    # Scalar loop for remaining elements
    xor %eax, %eax       # i = 0
.Lscalar_loop_inner:
    cmpq %rax, %rdi      # while i < n
    jge .Ldone

    movsd (%rsi,%rax,8), %xmm1   # load x[i]
    mulsd %xmm0, %xmm1          # multiply by a
    movsd %xmm1, (%rsi,%rax,8)  # store back

    inc %rax
    jmp .Lscalar_loop_inner

.Ldone:
    vzeroupper               # Clear upper AVX state
    ret
