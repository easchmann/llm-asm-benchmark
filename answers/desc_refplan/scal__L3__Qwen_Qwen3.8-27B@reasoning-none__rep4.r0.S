    .text
    .globl scal
    .type scal, @function
scal:
    # n in rdi, x in rsi, a in xmm0
    # We want to multiply x[i] by a for i in 0..n-1

    # Save rdi (n) and rsi (x) since we need them
    # Actually, let's use rcx for index, and keep n and x in registers
    # rdi = n, rsi = x, xmm0 = a

    # First, handle the vector part: process 4 doubles at a time using AVX
    # rax = n & ~3 (largest multiple of 4 <= n)
    mov     rax, rdi
    and     rax, -4

    # If n < 4, rax = 0, skip vector part
    # Set up for vector loop
    # ymm0 = broadcast of a (all 4 lanes = a)
    vmovddup ymm0, xmm0

    # Pointer to x is in rsi, but we'll use a separate index
    # Let's use rbx as the pointer for x in the loop
    mov     rbx, rsi

    # Vector loop: process 4 doubles at a time
    # i from 0 to rax/4 - 1, i.e., rax/4 iterations
    # We can use a counter: rcx = rax >> 2
    shr     rcx, 2

    # If rcx == 0, skip vector loop
    test    rcx, rcx
    jz      .Lscalar_start

.Lvector_loop:
    # Load 4 doubles from x + 8*i (but we're using rbx as pointer)
    vmulpd  ymm1, YMMWORD PTR [rbx], ymm0
    vmovapd YMMWORD PTR [rbx], ymm1
    add     rbx, 32
    dec     rcx
    jnz     .Lvector_loop

.Lscalar_start:
    # Now handle the remaining n - (n & ~3) elements
    # rbx currently points to x + 8*(n & ~3)
    # We need to process from rbx to original_x + 8*n
    # Let's compute how many remain
    # Original n was in rdi, we processed rax = n & ~3 elements
    # Remaining = n - rax
    mov     rcx, rdi
    sub     rcx, rax   # rcx = number of remaining elements (0 to 3)

    # If rcx == 0, we're done
    test    rcx, rcx
    jz      .Ldone

    # a is in xmm0 (we used vmovddup ymm0, xmm0, but xmm0 still has a in the low 64 bits)
    # Actually, vmovddup ymm0, xmm0 broadcasts xmm0 to ymm0, but xmm0 itself is unchanged.
    # So xmm0 still contains a.

.Lscalar_loop:
    movsd   xmm1, QWORD PTR [rbx]
    mulsd   xmm1, xmm0
    movsd   QWORD PTR [rbx], xmm1
    add     rbx, 8
    dec     rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
