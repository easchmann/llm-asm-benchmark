.text
.globl gesummv
.type gesummv, @function
gesummv:
    pushq %rbx                # save callee-saved rbx
    pushq %r12                # save callee-saved r12 (used for vec_limit)

    vmovsd %xmm0, %xmm6       # save alpha in xmm6
    vmovsd %xmm1, %xmm7       # save beta  in xmm7

    movq %rdi, %rbx           # rbx = n
    leaq (,%rbx,8), %r10      # r10 = stride = n * 8 (bytes per row)

    movq %rbx, %r11
    shrq $2, %r11             # r11 = n_vec = n / 4
    movq %r11, %r12
    shlq $2, %r12             # r12 = vec_limit = n_vec * 4

    xorq %rdi, %rdi           # rdi = i (outer loop index)

    # rsi = A_row, rdx = B_row, rcx = tmp_base, r8 = x_base, r9 = y_base

.outer_loop:
    vxorpd %ymm0, %ymm0, %ymm0    # tmp_acc = 0
    vxorpd %ymm1, %ymm1, %ymm1    # y_acc   = 0
    xorq %rax, %rax               # rax = j (element index)

    cmpq %r12, %rax
    jge .scalar_loop              # skip vector loop if n < 4

.vector_loop:
    vmovupd (%rsi,%rax,8), %ymm2      # load 4 doubles from A
    vmovupd (%rdx,%rax,8), %ymm3      # load 4 doubles from B
    vmovupd (%r8,%rax,8), %ymm4       # load 4 doubles from x
    vfmadd231pd %ymm4, %ymm2, %ymm0   # tmp_acc += A * x
    vfmadd231pd %ymm4, %ymm3, %ymm1   # y_acc   += B * x
    addq $4, %rax
    cmpq %r12, %rax
    jl .vector_loop

.scalar_loop:
    # Horizontal reduction of ymm0 and ymm1 to scalar in xmm0, xmm1
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0[0] = sum(tmp_acc)

    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1       # xmm1[0] = sum(y_acc)

    cmpq %rbx, %rax
    jge .scalar_done                  # no remainder elements

.scalar_loop_body:
    vmovsd (%rsi,%rax,8), %xmm2       # A[j]
    vmovsd (%rdx,%rax,8), %xmm3       # B[j]
    vmovsd (%r8,%rax,8), %xmm4        # x[j]
    vmulsd %xmm4, %xmm2, %xmm2        # A[j] * x[j]
    vmulsd %xmm4, %xmm3, %xmm3        # B[j] * x[j]
    vaddsd %xmm2, %xmm0, %xmm0        # tmp_sum += ...
    vaddsd %xmm3, %xmm1, %xmm1        # y_sum   += ...
    incq %rax
    cmpq %rbx, %rax
    jl .scalar_loop_body

.scalar_done:
    vmovsd %xmm0, (%rcx,%rdi,8)       # tmp[i] = tmp_sum

    # y[i] = alpha * tmp[i] + beta * y[i]
    vmulsd %xmm6, %xmm0, %xmm2        # alpha * tmp[i]
    vmulsd %xmm7, %xmm1, %xmm3        # beta  * y[i]
    vaddsd %xmm3, %xmm2, %xmm1        # y[i]
    vmovsd %xmm1, (%r9,%rdi,8)        # store y[i]

    # Advance to next row
    addq %r10, %rsi
    addq %r10, %rdx
    incq %rdi
    cmpq %rbx, %rdi
    jl .outer_loop

    popq %r12
    popq %rbx
    vzeroupper
    ret
