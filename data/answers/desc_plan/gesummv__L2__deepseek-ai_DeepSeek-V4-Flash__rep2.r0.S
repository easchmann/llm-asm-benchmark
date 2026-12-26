.globl gesummv
.text

gesummv:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp            # Align stack after 5 pushes (5*8=40, +8 = 48)

    # Load pointers from stack
    mov 48(%rsp), %r10      # x pointer (after our sub, at offset 48 from current rsp)
    mov 56(%rsp), %r11      # y pointer

    # Compute row stride in bytes: n * 8
    mov %rdi, %r12
    shl $3, %r12            # r12 = n * 8

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    # Phase 1: tmp = A*x
    xor %rbx, %rbx          # i = 0
    mov %rcx, %r13          # rowA = A
    mov %r9, %rax           # tmp_ptr = tmp

phase1_outer:
    cmp %rdi, %rbx
    jge phase1_done

    # Initialize accumulator to zero
    vxorps %ymm2, %ymm2, %ymm2

    # Inner loop over columns (vector part, 4 at a time)
    xor %r15, %r15          # j = 0
    mov %rdi, %r14
    and $-4, %r14           # r14 = n - (n % 4)  (multiple of 4)
    cmp %r14, %r15
    jge phase1_scalar

phase1_vector:
    vmovupd (%r10,%r15,8), %ymm4     # x[j..j+3]
    vmovupd (%r13,%r15,8), %ymm5     # A[i][j..j+3]
    vfmadd231pd %ymm4, %ymm5, %ymm2  # acc += A[i][j]*x[j]
    add $4, %r15
    cmp %r14, %r15
    jl phase1_vector

phase1_scalar:
    # Handle remainder (n % 4 elements)
    cmp %rdi, %r15
    jge phase1_store
phase1_scalar_loop:
    vmovsd (%r10,%r15,8), %xmm3      # x[j]
    vmovsd (%r13,%r15,8), %xmm4      # A[i][j]
    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2       # add to accumulator (low 64 bits)
    inc %r15
    cmp %rdi, %r15
    jl phase1_scalar_loop

phase1_store:
    # Store scalar result to tmp[i]
    vmovsd %xmm2, (%rax)
    
    # Advance to next row
    add %r12, %r13          # rowA += stride
    add $8, %rax            # tmp_ptr++
    inc %rbx
    jmp phase1_outer

phase1_done:

    # Phase 2: y = alpha*tmp + beta*B*x
    xor %rbx, %rbx          # i = 0
    mov %r8, %r14           # rowB = B
    mov %r10, %r15          # x_ptr (reuse register)
    mov %r9, %r10           # tmp_ptr (reuse)
    mov %r11, %r11          # y_ptr (already loaded)

phase2_outer:
    cmp %rdi, %rbx
    jge phase2_done

    # Load tmp[i] and scale by alpha
    vmovsd (%r10), %xmm2    # tmp[i]
    vmulsd %xmm0, %xmm2, %xmm2   # alpha * tmp[i]

    # Initialize B*x accumulator to zero
    vxorps %ymm3, %ymm3, %ymm3

    # Inner loop over columns (vector part)
    xor %r15, %r15          # j = 0
    mov %rdi, %r13
    and $-4, %r13           # multiple of 4
    cmp %r13, %r15
    jge phase2_scalar

phase2_vector:
    vmovupd (%r10,%r15,8), %ymm4     # x[j..j+3] (r10 still has x? No, r10 has tmp now)
    # Need x pointer - we saved it in r15 earlier but overwritten
    # Fix: we need to reload x pointer from stack
    mov 48(%rsp), %rax      # x pointer
    vmovupd (%rax,%r15,8), %ymm4     # x[j..j+3]
    vmovupd (%r14,%r15,8), %ymm5     # B[i][j..j+3]
    vfmadd231pd %ymm4, %ymm5, %ymm3  # acc += B[i][j]*x[j]
    add $4, %r15
    cmp %r13, %r15
    jl phase2_vector

phase2_scalar:
    # Handle remainder
    cmp %rdi, %r15
    jge phase2_combine
phase2_scalar_loop:
    mov 48(%rsp), %rax      # x pointer
    vmovsd (%rax,%r15,8), %xmm4      # x[j]
    vmovsd (%r14,%r15,8), %xmm5      # B[i][j]
    vmulsd %xmm4, %xmm5, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    inc %r15
    cmp %rdi, %r15
    jl phase2_scalar_loop

phase2_combine:
    # Scale B*x result by beta and add alpha*tmp
    vmulpd %ymm1, %ymm3, %ymm3       # beta * (B*x)
    # Extract scalar from accumulator
    vmovq %xmm3, %rax
    # Combine: y[i] = alpha*tmp[i] + beta*(B*x)
    vaddsd %xmm2, %xmm3, %xmm3
    # Store to y
    mov 56(%rsp), %rax      # y pointer
    vmovsd %xmm3, (%rax,%rbx,8)

    # Advance pointers
    add %r12, %r14          # rowB += stride
    add $8, %r10            # tmp_ptr++
    inc %rbx
    jmp phase2_outer

phase2_done:
    # Restore stack and registers
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
