.section .text
.align 16
.globl gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Save arguments
    movq %rdi, %r10          # r10 = n
    movq %rsi, %r12          # r12 = A base (will become rowA)
    movq %rdx, %r13          # r13 = B base (will become rowB)
    movq %rcx, %r14          # r14 = tmp base
    # %r8 = x base, %r9 = y base
    # %xmm0 = alpha, %xmm1 = beta

    # Precompute row stride in bytes: n * 8
    leaq (,%r10,8), %r11     # r11 = n * 8

    xorq %rbx, %rbx          # i = 0

.outer_loop:
    cmpq %r10, %rbx
    jge .end_outer

    # Zero vector accumulators
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6

    # Compute number of full vector iterations (n/4)
    movq %r10, %rax
    shrq $2, %rax            # rax = n_vec
    xorq %rdx, %rdx          # byte offset = 0

    # Vector loop
    testq %rax, %rax
    jz .vector_done
.vector_loop:
    vmovupd (%r8,%rdx), %ymm0        # load 4 doubles from x
    vmovupd (%r12,%rdx), %ymm1       # load 4 doubles from A row
    vmovupd (%r13,%rdx), %ymm2       # load 4 doubles from B row

    vmulpd %ymm0, %ymm1, %ymm3       # A * x
    vmulpd %ymm0, %ymm2, %ymm4       # B * x

    vaddpd %ymm3, %ymm5, %ymm5       # accumulate A
    vaddpd %ymm4, %ymm6, %ymm6       # accumulate B

    addq $32, %rdx                   # advance by 32 bytes (4 doubles)
    decq %rax
    jnz .vector_loop

.vector_done:
    # Horizontal sum of ymm5 -> xmm5
    vextractf128 $1, %ymm5, %xmm7
    vaddpd %xmm7, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5

    # Horizontal sum of ymm6 -> xmm6
    vextractf128 $1, %ymm6, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6

    # Remainder loop (process remaining 1-3 elements)
.remainder_loop:
    cmpq %r11, %rdx
    jge .remainder_done

    vmovsd (%r8,%rdx), %xmm7         # x[j]
    vmovsd (%r12,%rdx), %xmm8        # A[i][j]
    vmovsd (%r13,%rdx), %xmm9        # B[i][j]

    vmulsd %xmm7, %xmm8, %xmm8       # A * x
    vmulsd %xmm7, %xmm9, %xmm9       # B * x

    vaddsd %xmm8, %xmm5, %xmm5       # accumulate tmp_i
    vaddsd %xmm9, %xmm6, %xmm6       # accumulate y_i

    addq $8, %rdx
    jmp .remainder_loop

.remainder_done:
    # Store tmp[i] = sum(A[i]*x) (in xmm5)
    vmovsd %xmm5, (%r14,%rbx,8)

    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    vmulsd %xmm0, %xmm5, %xmm5       # alpha * tmp_i
    vmulsd %xmm1, %xmm6, %xmm6       # beta * y_i
    vaddsd %xmm5, %xmm6, %xmm6       # y_i

    # Store y[i]
    vmovsd %xmm6, (%r9,%rbx,8)

    # Next row
    incq %rbx
    addq %r11, %r12                  # rowA += n*8
    addq %r11, %r13                  # rowB += n*8
    jmp .outer_loop

.end_outer:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gesummv, .-gesummv
