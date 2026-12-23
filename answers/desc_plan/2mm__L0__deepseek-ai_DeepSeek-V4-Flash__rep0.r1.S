.globl mm2

.text

mm2:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %rbx          # ni
    movq %rsi, %rbp          # nj
    movq %rdx, %r12          # nk
    movq %rcx, %r13          # nl
    movsd %xmm0, %xmm10      # alpha
    movsd %xmm1, %xmm11      # beta

    # Stack args (after 6 pushes):
    # original 8(%rsp)  -> 56(%rsp)  = B
    # original 16(%rsp) -> 64(%rsp)  = C
    # original 24(%rsp) -> 72(%rsp)  = D
    movq 56(%rsp), %r15      # B
    movq 64(%rsp), %r9       # C
    movq 72(%rsp), %r10      # D

    # r8  = tmp (already)
    # r9  = C   (loaded)
    # r10 = D   (loaded)
    # r14 = A (need to preserve before clobbering r9)
    movq %r9, %r14           # A base

    # Phase 1: tmp = alpha * A * B
    xorq %rax, %rax          # i = 0
.L1_outer_i:
    cmpq %rbx, %rax
    jge .L1_done_i

    # A_row = A + i*nk*8
    movq %rax, %rcx
    imulq %r12, %rcx
    shlq $3, %rcx
    leaq (%r14,%rcx), %rdi   # A_row

    # tmp_row = tmp + i*nj*8
    movq %rax, %rcx
    imulq %rbp, %rcx
    shlq $3, %rcx
    leaq (%r8,%rcx), %rsi    # tmp_row

    xorq %rdx, %rdx          # j = 0
.L1_j_outer:
    cmpq %rbp, %rdx
    jge .L1_j_done

    # Check if j+3 < nj
    movq %rbp, %r11
    subq %rdx, %r11
    cmpq $4, %r11
    jl .L1_scalar_remainder

    # Vectorized 4 j's
    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0

    # B_ptr = B + j*8
    movq %rdx, %r11
    shlq $3, %r11
    leaq (%r15,%r11), %r12   # use r12 as B_ptr temporarily (nk still in r12? need to keep nk)
    # Actually, r12 holds nk. We'll save nk on stack and use r12 as B_ptr.
    pushq %r12               # save nk
    movq %r11, %r12          # B_ptr = offset j*8

    xorq %rcx, %rcx          # k = 0
.L1_k_vec:
    cmpq %r12, %rcx          # compare with nk? no, nk is saved; we need nk from stack.
    # Actually we can compare with saved nk from stack (at (%rsp) ) but that's messy.
    # Better: keep nk in r12 and use a different register for B_ptr. Use r13 for B_ptr? r13=nl needed later.
    # Let's redo: use r14 as A_base, r15 as B_base, r8 as tmp, r9 as C, r10 as D.
    # We need a free register for B_ptr. Use r11? but r11 is used for temp.
    # Let's just use r12 for B_ptr and store nk on stack for now.
    # Solution: use r14 as A_row, r15 as B_base, r8 as tmp_row, r9 as C, r10 as D.
    # We'll keep rbx=ni, rbp=nj, r12=nk, r13=nl. So r12 is nk.
    # For B_ptr, we can use r11. But r11 is used as temp. We'll just recompute B_ptr each k.
    # Simpler: we will use r11 as B_ptr each k.

    # Start over for this block.

    # Actually, let's just rewrite Phase 1 more cleanly without the mess above.
    # We'll use rdi=A_row, rsi=tmp_row, rdx=j, rcx=k, r11=temp.
    # But r12 = nk, so we can't use it as B_ptr. Use r11 as B_ptr.

    # So after the check, we have rdx=j, rdi=A_row, rsi=tmp_row.
    # Vectorized loop:
    xorq %rcx, %rcx          # k = 0
.L1_k_vec_v2:
    cmpq %r12, %rcx
    jge .L1_k_vec_done_v2

    # a = A_row[k]
    vmovsd (%rdi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # B_ptr_offset = (k*nj + j)*8
    movq %rcx, %r11
    imulq %rbp, %r11
    addq %rdx, %r11
    shlq $3, %r11
    vmovupd (%r15,%r11), %ymm2   # load 4 doubles from B

    vmulpd %ymm2, %ymm1, %ymm2   # a * b
    vmulpd %ymm10, %ymm2, %ymm2   # alpha * (a*b)
    vaddpd %ymm2, %ymm0, %ymm0   # acc += ...

    incq %rcx
    jmp .L1_k_vec_v2
.L1_k_vec_done_v2:
    # store acc to tmp_row + j*8
    movq %rdx, %r11
    shlq $3, %r11
    vmovupd %ymm0, (%rsi,%r11)

    addq $4, %rdx
    jmp .L1_j_outer

.L1_scalar_remainder:
    # scalar loop for j
.L1_scalar_j:
    cmpq %rbp, %rdx
    jge .L1_j_done

    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0
    xorq %rcx, %rcx              # k = 0
.L1_scalar_k:
    cmpq %r12, %rcx
    jge .L1_scalar_k_done

    # a = A_row[k]
    vmovsd (%rdi,%rcx,8), %xmm1
    # b = B[(k*nj + j)*8]
    movq %rcx, %r11
    imulq %rbp, %r11
    addq %rdx, %r11
    shlq $3, %r11
    vmovsd (%r15,%r11), %xmm2

    vmulpd %xmm1, %xmm2, %xmm2   # a*b
    vmulpd %xmm10, %xmm2, %xmm2   # alpha * a*b
    vaddpd %xmm2, %xmm0, %xmm0   # acc +=

    incq %rcx
    jmp .L1_scalar_k
.L1_scalar_k_done:
    movq %rdx, %r11
    shlq $3, %r11
    vmovsd %xmm0, (%rsi,%r11)

    incq %rdx
    jmp .L1_scalar_j

.L1_j_done:
    incq %rax
    jmp .L1_outer_i
.L1_done_i:

    # Phase 2: D = beta*D + tmp*C
    xorq %rax, %rax          # i = 0
.L2_outer_i:
    cmpq %rbx, %rax
    jge .L2_done_i

    # D_row = D + i*nl*8
    movq %rax, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx
    leaq (%r10,%rcx), %rdx   # D_row

    # tmp_row = tmp + i*nj*8
    movq %rax, %rcx
    imulq %rbp, %rcx
    shlq $3, %rcx
    leaq (%r8,%rcx), %rsi    # tmp_row

    xorq %rdi, %rdi          # j = 0
.L2_j_outer:
    cmpq %r13, %rdi
    jge .L2_j_done

    # Check if j+3 < nl
    movq %r13, %r11
    subq %rdi, %r11
    cmpq $4, %r11
    jl .L2_scalar_remainder

    # Vectorized 4 j's
    # acc = D_row[j..j+3] * beta
    movq %rdi, %r11
    shlq $3, %r11
    vmovupd (%rdx,%r11), %ymm0
    vmulpd %ymm11, %ymm0, %ymm0

    # C_ptr for these j's: C + j*8
    leaq (%r9,%r11), %r12   # we can use r12 (nk no longer needed)

    xorq %rcx, %rcx          # k = 0
.L2_k_vec:
    cmpq %rbp, %rcx
    jge .L2_k_vec_done

    # t = tmp_row[k]
    vmovsd (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # c_vec = C_ptr[k*nl*8]
    movq %rcx, %r11
    imulq %r13, %r11
    shlq $3, %r11
    vmovupd (%r12,%r11), %ymm2

    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq %rcx
    jmp .L2_k_vec
.L2_k_vec_done:
    movq %rdi, %r11
    shlq $3, %r11
    vmovupd %ymm0, (%rdx,%r11)

    addq $4, %rdi
    jmp .L2_j_outer

.L2_scalar_remainder:
    # scalar loop for j
.L2_scalar_j:
    cmpq %r13, %rdi
    jge .L2_j_done

    # acc = D_row[j] * beta
    movq %rdi, %r11
    shlq $3, %r11
    vmovsd (%rdx,%r11), %xmm0
    vmulpd %xmm11, %xmm0, %xmm0

    xorq %rcx, %rcx          # k = 0
.L2_scalar_k:
    cmpq %rbp, %rcx
    jge .L2_scalar_k_done

    # t = tmp_row[k]
    vmovsd (%rsi,%rcx,8), %xmm1
    # c = C[k*nl + j]
    movq %rcx, %r11
    imulq %r13, %r11
    addq %rdi, %r11
    shlq $3, %r11
    vmovsd (%r9,%r11), %xmm2

    vfmadd231pd %xmm1, %xmm2, %xmm0

    incq %rcx
    jmp .L2_scalar_k
.L2_scalar_k_done:
    movq %rdi, %r11
    shlq $3, %r11
    vmovsd %xmm0, (%rdx,%r11)

    incq %rdi
    jmp .L2_scalar_j

.L2_j_done:
    incq %rax
    jmp .L2_outer_i
.L2_done_i:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
