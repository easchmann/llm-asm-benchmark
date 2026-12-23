.text
.globl gesummv
.type gesummv, @function

gesummv:
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %r12

    # Copy arguments to safe registers
    mov %rdi, %r11          # r11 = n
    xor %r10, %r10          # r10 = i = 0
    lea (,%r11,8), %r12     # r12 = n * 8 (bytes per row)

.outer_loop:
    # if (i >= n) goto done
    cmp %r11, %r10
    jge .done

    # Zero vector accumulators for tmp and y
    vxorpd %ymm2, %ymm2, %ymm2   # acc_tmp = 0
    vxorpd %ymm3, %ymm3, %ymm3   # acc_y   = 0

    # j = 0
    xor %rdi, %rdi

    # If n < 4, skip vector loop
    cmp $4, %r11
    jl .vector_done

    # Limit for vector loop: n - 4 (we can process while j <= n-4)
    mov %r11, %rax
    sub $4, %rax

.vector_loop:
    # Load vector x[j..j+3]
    vmovupd (%r8,%rdi,8), %ymm4
    # Load vector A[i*n + j .. j+3]
    vmovupd (%rsi,%rdi,8), %ymm5
    # Load vector B[i*n + j .. j+3]
    vmovupd (%rdx,%rdi,8), %ymm6

    # acc_tmp += A * x
    vmulpd %ymm4, %ymm5, %ymm7
    vaddpd %ymm7, %ymm2, %ymm2

    # acc_y += B * x
    vmulpd %ymm4, %ymm6, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3

    add $4, %rdi
    cmp %rax, %rdi
    jle .vector_loop

.vector_done:
    # Horizontal sum of acc_tmp (ymm2) -> xmm8
    vextractf128 $1, %ymm2, %xmm10
    vaddpd %xmm10, %xmm2, %xmm10
    vunpckhpd %xmm10, %xmm10, %xmm11
    vaddpd %xmm11, %xmm10, %xmm8   # xmm8 contains sum

    # Horizontal sum of acc_y (ymm3) -> xmm9
    vextractf128 $1, %ymm3, %xmm10
    vaddpd %xmm10, %xmm3, %xmm10
    vunpckhpd %xmm10, %xmm10, %xmm11
    vaddpd %xmm11, %xmm10, %xmm9   # xmm9 contains sum

    # Scalar remainder loop: while j < n
    cmp %r11, %rdi
    jge .scalar_done

.scalar_loop:
    # Load scalar values
    vmovsd (%r8,%rdi,8), %xmm4    # x[j]
    vmovsd (%rsi,%rdi,8), %xmm5    # A[i*n+j]
    vmovsd (%rdx,%rdi,8), %xmm6    # B[i*n+j]

    # tmp_i += A[j] * x[j]
    vmulsd %xmm4, %xmm5, %xmm7
    vaddsd %xmm7, %xmm8, %xmm8

    # y_i += B[j] * x[j]
    vmulsd %xmm4, %xmm6, %xmm7
    vaddsd %xmm7, %xmm9, %xmm9

    inc %rdi
    cmp %r11, %rdi
    jl .scalar_loop

.scalar_done:
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    vmulsd %xmm0, %xmm8, %xmm10   # alpha * tmp_i
    vmulsd %xmm1, %xmm9, %xmm11   # beta  * y_i
    vaddsd %xmm10, %xmm11, %xmm11 # result

    # Store results
    vmovsd %xmm8, (%rcx)   # tmp[i] = tmp_i
    vmovsd %xmm11, (%r9)   # y[i] = result

    # Advance pointers
    add $8, %rcx    # tmp_ptr++
    add $8, %r9     # y_ptr++
    add %r12, %rsi  # A_row += n*8
    add %r12, %rdx  # B_row += n*8

    inc %r10        # i++
    jmp .outer_loop

.done:
    vzeroupper
    pop %r12
    pop %rbp
    ret

.size gesummv, .-gesummv
