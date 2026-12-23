.section .text
.globl atax
.type atax, @function
atax:
    # Save callee-saved register %r15 (used to hold m across both row loops)
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    #   %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp
    movq    %rdi, %r15            # %r15 = m (preserved for second loop)

    # ------------------------------------------------------------
    # Zero the output array y (length n)
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0   # zero vector
    movq    %rsi, %rax            # n
    shrq    $2, %rax              # n_vec = n / 4
    testq   %rax, %rax
    jz      1f                    # skip vector stores if n < 4
    movq    %r8, %rdi             # %rdi = y pointer
2:
    vmovupd %ymm0, (%rdi)         # store 4 zeros
    addq    $32, %rdi
    decq    %rax
    jnz     2b
1:
    movq    %rsi, %rax
    andq    $3, %rax              # n_rem = n % 4
    testq   %rax, %rax
    jz      after_zero_y          # no remainder
    # scalar remainder loop
3:
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     3b
after_zero_y:

    # ------------------------------------------------------------
    # Precompute loop constants
    # ------------------------------------------------------------
    movq    %rsi, %rax            # n
    salq    $3, %rax              # row_stride = n * 8 (bytes)
    movq    %rax, %r11            # %r11 = row_stride
    movq    %rsi, %rax
    shrq    $2, %rax              # n_vec = n / 4
    movq    %rax, %r12            # %r12 = n_vec
    movq    %rsi, %rax
    andq    $3, %rax              # n_rem = n % 4
    movq    %rax, %r13            # %r13 = n_rem

    movq    %rdx, %r10            # %r10 = row_ptr (starts at A)
    movq    %r9,  %r14            # %r14 = tmp_ptr (starts at tmp)

    # ------------------------------------------------------------
    # First pass: tmp[i] = dot(A[i], x) for each row i
    # ------------------------------------------------------------
    movq    %r15, %rax            # outer loop counter = m
    testq   %rax, %rax
    jz      after_first_pass      # m >= 1 per problem, but safe
.first_row_loop:
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0
    movq    %r10, %rdi            # %rdi = current row pointer
    movq    %rcx, %rsi            # %rsi = x pointer (x_base in %rcx)
    movq    %r12, %rax            # inner vector counter = n_vec
    testq   %rax, %rax
    jz      .first_horizontal
.first_vec_loop:
    vmovupd (%rdi), %ymm1         # load 4 doubles from A
    vmovupd (%rsi), %ymm2         # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1   # multiply
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     .first_vec_loop
.first_horizontal:
    # Horizontal sum of %ymm0 (4 doubles) -> scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # low 64 bits = total sum

    # Remainder elements (1..3)
    movq    %r13, %rax            # n_rem
    testq   %rax, %rax
    jz      .first_store
.first_remainder_loop:
    movsd   (%rdi), %xmm1         # A element
    mulsd   (%rsi), %xmm1         # * x element
    addsd   %xmm1, %xmm0          # accumulate
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jnz     .first_remainder_loop
.first_store:
    movsd   %xmm0, (%r14)         # store tmp[i]
    addq    %r11, %r10            # advance row_ptr by row_stride
    addq    $8, %r14              # advance tmp_ptr
    decq    %rax                  # decrement outer counter (in %rax)
    jnz     .first_row_loop
after_first_pass:

    # ------------------------------------------------------------
    # Second pass: y += tmp[i] * A[i] for each row i
    # ------------------------------------------------------------
    movq    %r9,  %r14            # reset tmp_ptr to tmp
    movq    %rdx, %r10            # reset row_ptr to A
    # %r8 = y_base (constant), %r11 = row_stride, %r12 = n_vec, %r13 = n_rem
    # outer loop counter = m (still in %r15)
    testq   %r15, %r15
    jz      after_second_pass
.second_row_loop:
    movsd   (%r14), %xmm0         # load tmp[i]
    vbroadcastsd %xmm0, %ymm0     # broadcast to all 4 lanes
    movq    %r10, %rdi            # %rdi = current row pointer
    movq    %r8,  %rsi            # %rsi = y pointer
    movq    %r12, %rax            # inner vector counter = n_vec
    testq   %rax, %rax
    jz      .second_remainder
.second_vec_loop:
    vmovupd (%rdi), %ymm1         # load A chunk
    vmovupd (%rsi), %ymm2         # load y chunk
    vmulpd  %ymm0, %ymm1, %ymm1   # A * tmp[i]
    vaddpd  %ymm1, %ymm2, %ymm2   # y + ...
    vmovupd %ymm2, (%rsi)         # store back to y
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     .second_vec_loop
.second_remainder:
    movq    %r13, %rax            # n_rem
    testq   %rax, %rax
    jz      .second_row_done
.second_remainder_loop:
    movsd   (%rdi), %xmm1         # A element
    mulsd   %xmm0, %xmm1          # * tmp[i]
    addsd   (%rsi), %xmm1         # + y element
    movsd   %xmm1, (%rsi)         # store back
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jnz     .second_remainder_loop
.second_row_done:
    addq    %r11, %r10            # next row
    addq    $8, %r14              # next tmp element
    decq    %r15
    jnz     .second_row_loop
after_second_pass:

    vzeroupper                    # clean up AVX state
    popq    %r15
    ret

.size atax, .-atax
