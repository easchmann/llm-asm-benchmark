.section .text
.globl histogram
.type histogram, @function
histogram:
    # Arguments:
    #   rdi = n (number of elements)
    #   rsi = data (const long*)
    #   rdx = nbins (number of bins)
    #   rcx = hist (long*)
    #
    # We zero hist using AVX2 (256-bit) stores, then scalar loop to accumulate.

    # Save callee-saved registers we might use (none needed, but keep rbx for safety if used)
    # We'll use r8, r9, r10, r11 as temporaries (caller-saved).

    # Zero hist array
    mov     r8, rcx                 # r8 = hist pointer
    mov     r9, rdx                 # r9 = nbins
    vxorps  ymm0, ymm0, ymm0        # zero ymm0 (4 x 64-bit zeros)

    # Vectorized zeroing: 4 elements per iteration (32 bytes)
    mov     r10, r9
    shr     r10, 2                  # r10 = nbins / 4
    test    r10, r10
    jz      .zero_remainder
.zero_loop:
    vmovdqu [r8], ymm0
    add     r8, 32
    dec     r10
    jnz     .zero_loop

.zero_remainder:
    and     r9, 3                   # remainder = nbins % 4
    jz      .main_loop
    mov     rax, 0
.rem_zero_loop:
    mov     [r8], rax
    add     r8, 8
    dec     r9
    jnz     .rem_zero_loop

    # Main histogram loop
    # rdi = n, rsi = data, rcx = hist (base)
.main_loop:
    mov     r9, rdi
    shr     r9, 2                   # process 4 elements per iteration
    test    r9, r9
    jz      .main_remainder

.main_vector_loop:
    # Load 4 indices from data
    mov     rax, [rsi]
    add     qword ptr [rcx + rax*8], 1
    mov     rax, [rsi + 8]
    add     qword ptr [rcx + rax*8], 1
    mov     rax, [rsi + 16]
    add     qword ptr [rcx + rax*8], 1
    mov     rax, [rsi + 24]
    add     qword ptr [rcx + rax*8], 1
    add     rsi, 32
    dec     r9
    jnz     .main_vector_loop

.main_remainder:
    and     rdi, 3
    jz      .done
.rem_loop:
    mov     rax, [rsi]
    add     qword ptr [rcx + rax*8], 1
    add     rsi, 8
    dec     rdi
    jnz     .rem_loop

.done:
    vzeroupper                      # Clean up AVX state
    ret

.size histogram, .-histogram
