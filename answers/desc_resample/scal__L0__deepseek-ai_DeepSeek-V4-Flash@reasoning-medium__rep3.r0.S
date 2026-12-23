/* scal.S */
.text
.globl scal
.type scal, @function
scal:
    # Input:  %rdi = n (long), %xmm0 = a (double), %rsi = x (double*)
    # Output: x[i] = a * x[i] for i = 0..n-1, updated in place

    mov      %rdi, %rcx            # rcx = n (remaining count)
    mov      %rsi, %rdx            # rdx = pointer to current element

    # Broadcast scalar a into all four lanes of ymm0 (AVX2)
    vbroadcastsd %xmm0, %ymm0

    # If n < 4, skip vector loop
    cmp      $4, %rcx
    jl       .Lscalar

.Lvector_loop:
    # Load 4 doubles, multiply by broadcasted a, store back
    vmovupd  (%rdx), %ymm1
    vmulpd   %ymm0, %ymm1, %ymm1
    vmovupd  %ymm1, (%rdx)

    add      $32, %rdx             # advance by 4*8 bytes
    sub      $4, %rcx
    cmp      $4, %rcx
    jge      .Lvector_loop

.Lscalar:
    # Handle remaining 0..3 elements
    test     %rcx, %rcx
    jz       .Ldone

.Lscalar_loop:
    movsd    (%rdx), %xmm1
    mulsd    %xmm0, %xmm1
    movsd    %xmm1, (%rdx)

    add      $8, %rdx              # advance by 8 bytes
    dec      %rcx
    jnz      .Lscalar_loop

.Ldone:
    vzeroupper                     # clear upper ymm bits (good practice)
    ret
.size scal, .-scal
