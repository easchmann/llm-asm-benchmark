.section .text
.global trmv
.type trmv, @function
.p2align 4
trmv:
    # Arguments:
    #   rdi = n (long)
    #   rsi = L (const double *)
    #   rdx = x (const double *)
    #   rcx = y (double *)
    #
    # Register usage:
    #   r8  = y pointer
    #   r9  = n * 8 (bytes per row)
    #   r10 = inner loop index j
    #   r11 = current row pointer (L + i*n)
    #   rax = outer loop index i
    #   rcx = vector loop limit (i-3)
    #   ymm0 = vector accumulator
    #   xmm3 = scalar accumulator

    mov     %rcx, %r8             # y_ptr = y
    imul    $8, %rdi, %r9         # n8 = n * 8
    mov     %rsi, %r11            # row_ptr = L
    xor     %rax, %rax            # i = 0

.outer_loop:
    cmp     %rdi, %rax
    jge     .done                 # if i >= n, exit

    # Zero accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm3, %xmm3, %xmm3

    # Initialize inner loop index j = 0 for every row
    xor     %r10, %r10

    # Vectorized loop processes 4 doubles per iteration (j <= i-3)
    cmp     $3, %rax
    jl      .scalar_loop          # if i < 3, skip vector loop

    lea     -3(%rax), %rcx        # rcx = i - 3

.vec_loop_check:
    cmp     %rcx, %r10
    jg      .vector_done

.vec_loop_body:
    vmovupd (%r11,%r10,8), %ymm1  # load 4 elements of L row
    vmovupd (%rdx,%r10,8), %ymm2  # load 4 elements of x
    vmulpd  %ymm1, %ymm2, %ymm1   # ymm1 = L * x
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate in ymm0
    add     $4, %r10              # j += 4
    jmp     .vec_loop_check

.vector_done:
    # Reduce ymm0 (4 doubles) to a scalar and add to xmm3
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # add low and high halves
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add: xmm0[0] = sum of all 4
    vaddsd  %xmm0, %xmm3, %xmm3       # add to scalar accumulator

.scalar_loop:
    # Process remaining elements (j from current r10 to i inclusive)
    cmp     %rax, %r10
    jg      .store_result

    vmovsd  (%r11,%r10,8), %xmm1      # load L[i,j]
    vmovsd  (%rdx,%r10,8), %xmm2      # load x[j]
    vmulsd  %xmm1, %xmm2, %xmm1       # xmm1 = L * x
    vaddsd  %xmm1, %xmm3, %xmm3       # accumulate
    inc     %r10
    jmp     .scalar_loop

.store_result:
    vmovsd  %xmm3, (%r8,%rax,8)       # y[i] = sum

    # Advance to next row
    inc     %rax
    add     %r9, %r11                 # row_ptr += n*8
    jmp     .outer_loop

.done:
    ret

.size trmv, .-trmv
