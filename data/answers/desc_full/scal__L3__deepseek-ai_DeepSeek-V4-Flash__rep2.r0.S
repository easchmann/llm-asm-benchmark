.globl scal
scal:
    # System V: rdi = n, xmm0 = a, rsi = x
    # Check for small n
    cmp $4, %rdi
    jl .Lscalar_loop

    # Vectorized path for n >= 4
    # Prepare vector with a replicated
    vbroadcastsd %xmm0, %ymm1

    # Process 4 elements at a time with AVX2
    xor %rax, %rax           # i = 0
.Lvector_loop:
    # Check if we can process 4 more
    lea 4(%rax), %rcx
    cmp %rcx, %rdi
    jl .Lvector_done

    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    add $4, %rax
    jmp .Lvector_loop

.Lvector_done:
    # Remaining elements (0-3)
    cmp %rax, %rdi
    je .Ldone
    jmp .Lscalar_tail

.Lscalar_loop:
    # Handle 1 element at a time for n < 4
    xor %rax, %rax
.Lscalar_tail:
    cmp %rax, %rdi
    je .Ldone
    mulsd %xmm0, (%rsi,%rax,8)
    inc %rax
    jmp .Lscalar_tail

.Ldone:
    vzeroupper
    ret
