# mm2.s
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A,
#          const double *B, const double *C,
#          double *D)

    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Save callee-saved registers
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp               # align stack

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8  = tmp, r9  = A
    # 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
    movq  %rdi, %r14             # ni
    movq  %rsi, %r15             # nj
    movq  %rdx, %r13             # nk
    movq  %rcx, %r12             # nl
    movq  16(%rbp), %rbx         # B
    movq  24(%rbp), %r11         # C (careful - will use %r11 later)
    movq  32(%rbp), %rdx         # D

    # ---- Step 1: tmp = alpha * A * B (ni x nj) ----
    # Loop over i in [0, ni)
    xorq  %r10, %r10             # i = 0
.Li_loop:
    cmpq  %r14, %r10
    jge   .Lend_i

    # Loop over j in [0, nj)
    xorq  %r9, %r9               # j = 0 (reuse r9 since A is saved in stack)
    # Actually, keep r9 as A pointer, use another reg for j
    # Let me use rbx for i, and another for j
    # This is getting messy. Let me use a cleaner register allocation.
    
    # Use:
    # r14 = ni, r15 = nj, r13 = nk, r12 = nl
    # rbx = B, r11 = C, rdx = D
    # r8 = tmp, r9 = A
    # r10 = i, r11 = j (but we need C...)
    
    # Let me save C to stack temporarily:
    pushq %r11                    # save C on stack
    movq  24(%rbp), %r11         # C pointer
    # Now we have:
    # r10 = i, r11 = C pointer, r12 = nl, r13 = nk, r14 = ni, r15 = nj
    # rbx = B, rdx = D, r8 = tmp, r9 = A
    # We need a register for loop variables. Let use rsi, rdi, rcx, rax for inner loops.
    
    # Actually, let me restructure:
    # r14 = ni, r15 = nj, r13 = nk, r12 = nl
    # rbx = B, r11 = C, rdx = D, r8 = tmp, r9 = A
    # r10 = i, rsi = j, rdi = l, rax = k, rcx = temp offset
    # But wait, rdi is already used as argument... we've saved all args already
    # Let me use:
    # rcx = temp, rsi = temp2, rdi = temp3
    
    # Actually, let me simply reassign:
    # r12 = nl, r13 = nk, r14 = ni, r15 = nj
    # rbx = B, r11 = C, rdx = D, r8 = tmp, r9 = A
    # We have plenty of registers. Let me use:
    # r10 = i, rsi = j, rdi = l, rax = k
    # rcx = temp offset, rbp = pointer base
    
    # This is getting overly complicated. Let me write it cleanly:

    # Step 1: tmp = alpha * A * B
    xorq  %r10, %r10             # i = 0
.Li_loop:
    cmpq  %r14, %r10
    jge   .Lend_i

    xorq  %rsi, %rsi             # j = 0
.Lj_loop:
    cmpq  %r15, %rsi
    jge   .Lend_j

    vxorpd %xmm2, %xmm2, %xmm2   # accumulator = 0
    xorq  %rax, %rax             # k = 0
.Lk_loop:
    cmpq  %r13, %rax
    jge   .Lend_k

    # Load A[i*nk + k]
    movq  %r10, %rcx
    imulq %r13, %rcx             # i*nk
    addq  %rax, %rcx             # i*nk + k
    vmovsd (%r9,%rcx,8), %xmm3   # A_val

    # Load B[k*nj + j]
    movq  %rax, %rcx
    imulq %r15, %rcx             # k*nj
    addq  %rsi, %rcx             # k*nj + j
    vmovsd (%rbx,%rcx,8), %xmm4  # B_val

    vfmadd231sd %xmm3, %xmm4, %xmm2   # acc += A_val * B_val

    incq  %rax
    jmp   .Lk_loop
.Lend_k:
    vmulsd %xmm0, %xmm2, %xmm2   # alpha * acc

    movq  %r10, %rcx
    imulq %r15, %rcx             # i*nj
    addq  %rsi, %rcx             # i*nj + j
    vmovsd %xmm2, (%r8,%rcx,8)   # tmp[i*nj+j] = alpha * sum

    incq  %rsi
    jmp   .Lj_loop
.Lend_j:
    incq  %r10
    jmp   .Li_loop
.Lend_i:

    # Step 2: D = tmp * C + beta * D
    xorq  %r10, %r10             # i = 0
.Li2_loop:
    cmpq  %r14, %r10
    jge   .Lend_i2

    xorq  %rdi, %rdi             # l = 0
.Ll_loop:
    cmpq  %r12, %rdi
    jge   .Lend_l

    vxorpd %xmm3, %xmm3, %xmm3   # sum = 0
    xorq  %rsi, %rsi             # j = 0
.Lj2_loop:
    cmpq  %r15, %rsi
    jge   .Lend_j2

    # load tmp[i*nj + j]
    movq  %r10, %rcx
    imulq %r15, %rcx
    addq  %rsi, %rcx
    vmovsd (%r8,%rcx,8), %xmm4   # tmp_val

    # load C[j*nl + l]
    movq  %rsi, %rcx
    imulq %r12, %rcx             # j*nl
    addq  %rdi, %rcx             # j*nl + l
    vmovsd (%r11,%rcx,8), %xmm5  # C_val

    vfmadd231sd %xmm4, %xmm5, %xmm3   # sum += tmp_val * C_val

    incq  %rsi
    jmp   .Lj2_loop
.Lend_j2:
    # sum in xmm3
    movq  %r10, %rcx
    imulq %r12, %rcx
    addq  %rdi, %rcx
    vmovsd (%rdx,%rcx,8), %xmm6   # D_old

    vmulsd %xmm1, %xmm6, %xmm6   # beta * D_old
    vaddsd %xmm3, %xmm6, %xmm6   # + sum

    vmovsd %xmm6, (%rdx,%rcx,8)  # D[i*nl+l] = result

    incq  %rdi
    jmp   .Ll_loop
.Lend_l:
    incq  %r10
    jmp   .Li2_loop
.Lend_i2:

    # Restore
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size mm2, .-mm2
