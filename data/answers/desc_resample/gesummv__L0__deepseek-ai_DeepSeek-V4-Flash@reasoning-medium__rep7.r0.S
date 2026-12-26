.globl gesummv
.type gesummv, @function
gesummv:
    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Load arguments
    movq %rdi, %rbx          // n
    movq %rcx, %r12          // A
    movq %r8, %r13           // B
    movq %r9, %r14           // tmp
    movq 48(%rsp), %r15      // x
    movq 56(%rsp), %rcx      // y

    // Set up pointers for iteration
    movq %r12, %rsi          // row_A = A
    movq %r13, %rdx          // row_B = B
    movq %r14, %rdi          // tmp_ptr = tmp
    movq %rcx, %r8           // y_ptr = y
    movq %r15, %r9           // x_ptr = x

    xorl %r10d, %r10d        // i = 0

.Lloop_i:
    cmpq %rbx, %r10
    jge .Ldone

    // Accumulators for tmp[i] and y[i]
    vxorpd %ymm2, %ymm2, %ymm2   // sum_tmp
    vxorpd %ymm3, %ymm3, %ymm3   // sum_y
    xorl %r11d, %r11d            // j = 0

    // ---- Vectorized main loop (4 doubles at a time) ----
    leaq -4(%rbx), %rax          // n - 4
    cmpq %rax, %r11
    jg .Lskip_vec

.Lvec_loop:
    vmovupd (%r9,%r11,8), %ymm4    // x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5   // A[i*n+j..j+3]
    vmovupd (%rdx,%r11,8), %ymm6   // B[i*n+j..j+3]
    vmulpd %ymm4, %ymm5, %ymm5     // A*x
    vmulpd %ymm4, %ymm6, %ymm6     // B*x
    vaddpd %ymm5, %ymm2, %ymm2     // tmp_sum += A*x
    vaddpd %ymm6, %ymm3, %ymm3     // y_sum += B*x
    addq $4, %r11
    cmpq %rax, %r11
    jle .Lvec_loop

.Lskip_vec:
    // ---- Scalar tail ----
    cmpq %rbx, %r11
    jge .Linner_done

.Lscalar_loop:
    movsd (%rsi,%r11,8), %xmm5     // A[i*n+j]
    movsd (%rdx,%r11,8), %xmm6     // B[i*n+j]
    movsd (%r9,%r11,8), %xmm7      // x[j]
    vmulsd %xmm5, %xmm7, %xmm5     // A*x
    vmulsd %xmm6, %xmm7, %xmm6     // B*x
    vaddsd %xmm5, %xmm2, %xmm2     // tmp_sum += A*x
    vaddsd %xmm6, %xmm3, %xmm3     // y_sum += B*x
    incq %r11
    cmpq %rbx, %r11
    jl .Lscalar_loop

.Linner_done:
    // Reduce vector accumulators to scalar
    vextractf128 $1, %ymm2, %xmm7
    vaddpd %xmm7, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm7
    vaddpd %xmm7, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    // y[i] = alpha * tmp[i] + beta * y[i]
    vmulsd %xmm0, %xmm2, %xmm4     // alpha * tmp[i]
    vmulsd %xmm1, %xmm3, %xmm5     // beta * y[i]
    vaddsd %xmm4, %xmm5, %xmm6     // final result

    // Store results
    movsd %xmm2, (%rdi)            // tmp[i] = tmp[i]
    movsd %xmm6, (%r8)             // y[i] = final

    // Advance to next row
    movq %rbx, %rax
    shlq $3, %rax                  // n * 8
    addq %rax, %rsi                // row_A += n*8
    addq %rax, %rdx                // row_B += n*8
    addq $8, %rdi                  // tmp_ptr++
    addq $8, %r8                   // y_ptr++

    incq %r10                      // i++
    jmp .Lloop_i

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gesummv, .-gesummv
