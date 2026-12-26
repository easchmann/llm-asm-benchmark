.section .text
.global trmv
.type trmv, @function
trmv:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14

    # Arguments (System V AMD64):
    # rdi = n (long)
    # rsi = L (const double*)
    # rdx = x (const double*)
    # rcx = y (double*)

    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r14          # r14 = L_row_ptr (start of current row)
    movq %rdx, %r12          # r12 = x_base
    movq %rcx, %r13          # r13 = y_ptr (current output element)
    # Row stride in bytes = n * 8
    movq %rbx, %rbp
    shlq $3, %rbp            # rbp = n * 8

    xorq %r8, %r8            # r8 = i = 0

.outer_loop:
    cmpq %r8, %rbx
    je .done

    # Vector accumulator for dot product
    vxorpd %ymm0, %ymm0, %ymm0

    # j = 0 (element index)
    xorq %r9, %r9

    # Number of full vector (4-element) iterations: (i+1) / 4
    movq %r8, %rax
    incq %rax
    shrq $2, %rax
    testq %rax, %rax
    jz .scalar_loop          # no full vectors, go directly to scalar loop

    # Vector loop
    movq %rax, %rcx          # rcx = vector iteration count
.vector_loop:
    vmovupd (%r14,%r9,8), %ymm1   # load 4 doubles from L row
    vmovupd (%r12,%r9,8), %ymm2   # load 4 doubles from x
    vmulpd %ymm1, %ymm2, %ymm1    # multiply
    vaddpd %ymm1, %ymm0, %ymm0    # accumulate
    addq $4, %r9                  # j += 4
    decq %rcx
    jnz .vector_loop

    # Horizontal sum of ymm0 (4 doubles) -> xmm3 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0    # xmm0 = [a0+a2, a1+a3]
    vmovhlps %xmm0, %xmm0, %xmm1  # xmm1 = high 64 bits (a1+a3)
    vaddsd %xmm1, %xmm0, %xmm0    # xmm0 = total sum (low 64 bits)
    vmovsd %xmm0, %xmm3
    jmp .scalar_loop_entry

.scalar_loop:
    # No vector iterations: accumulator is zero
    vxorpd %xmm3, %xmm3, %xmm3

.scalar_loop_entry:
    movq %r9, %rax          # rax = j (starting index for scalar loop)
.scalar_loop_body:
    cmpq %rax, %r8
    ja .store_result        # if j > i, done
    vmovsd (%r14,%rax,8), %xmm4
    vmovsd (%r12,%rax,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    incq %rax
    jmp .scalar_loop_body

.store_result:
    vmovsd %xmm3, (%r13)    # store y[i]
    addq %rbp, %r14         # advance to next row (L_row_ptr += n*8)
    addq $8, %r13           # advance y_ptr
    incq %r8                # i++
    jmp .outer_loop

.done:
    # Epilogue: restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size trmv, .-trmv
