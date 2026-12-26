.globl atax
.type atax, @function

.text
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    pushq %rbp
    movq %rsp, %rbp

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Zero y[0..n-1] using SSE (8-byte stores)
    xorps %xmm0, %xmm0
    movq %r8, %r10               # r10 = y pointer
    movq %rsi, %r11              # r11 = n
    # Use 16-byte stores for the bulk, then handle remainder
    movq %r11, %rax
    shrq $1, %rax                # number of 2-element (16-byte) chunks
    je .Lzero_rem
.Lzero_vec2:
    movlpd %xmm0, (%r10)
    movhpd %xmm0, 8(%r10)
    addq $16, %r10
    decq %rax
    jnz .Lzero_vec2
.Lzero_rem:
    movq %r11, %rax
    andq $1, %rax                # remainder n % 2
    jz .Lzero_done
    movsd %xmm0, (%r10)
.Lzero_done:

    # Outer loop over rows i = 0 .. m-1
    xorq %r12, %r12              # i = 0
.Lrow_loop:
    cmpq %rdi, %r12
    jge .Lend

    # Compute row pointer: A + i*n
    movq %r12, %r13              # r13 = i
    imulq %rsi, %r13             # r13 = i*n
    leaq (%rdx,%r13,8), %r14     # r14 = A + i*n*8 = &A[i][0]

    # tmp[i] = sum_j A[i][j] * x[j]
    xorps %xmm0, %xmm0           # accumulator
    xorq %r15, %r15              # j = 0
.Lcol_sum:
    cmpq %rsi, %r15
    jge .Lsum_done
    movsd (%r14,%r15,8), %xmm1   # A[i][j]
    mulsd (%rcx,%r15,8), %xmm1   # * x[j]
    addsd %xmm1, %xmm0
    incq %r15
    jmp .Lcol_sum
.Lsum_done:
    # Store tmp[i] at index i (not i*n)
    movsd %xmm0, (%r9,%r12,8)    # tmp[i]  (offset = i*8)

    # Now update y[j] += A[i][j] * tmp[i]
    movsd (%r9,%r12,8), %xmm2    # tmp[i]
    xorq %r15, %r15              # j = 0
.Lcol_y:
    cmpq %rsi, %r15
    jge .Lrow_done
    movsd (%r14,%r15,8), %xmm3   # A[i][j]
    mulsd %xmm2, %xmm3           # * tmp[i]
    movsd (%r8,%r15,8), %xmm4    # y[j]
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r8,%r15,8)    # store y[j]
    incq %r15
    jmp .Lcol_y

.Lrow_done:
    incq %r12                    # i++
    jmp .Lrow_loop

.Lend:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size atax, .-atax
