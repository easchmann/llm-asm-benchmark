    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save dimensions in callee-saved registers
    movq %rdi, %rbx          # ni
    movq %rsi, %r12          # nj
    movq %rdx, %r13          # nk
    movq %rcx, %r14          # nl
    movq %r8, %r15           # tmp

    # Load B from stack (offset 56 = 8*7 bytes past rsp after 6 pushes)
    movq 56(%rsp), %r10      # B

    # A is still in r9

    # Save alpha and beta in xmm12, xmm13 (callee-saved registers won't be touched)
    vmovapd %xmm0, %xmm12
    vmovapd %xmm1, %xmm13

    # ============ Phase 1: tmp = alpha * A * B ============
    xorl %ebp, %ebp          # i = 0
.Lp1_i:
    cmpq %rbx, %rbp
    jge .Lp2_start

    # Compute tmp_row = tmp + i*nj
    movq %rbp, %rax
    imulq %r12, %rax
    leaq (%r15,%rax,8), %r8   # r8 = tmp_row

    # Compute A_row = A + i*nk
    movq %rbp, %rax
    imulq %r13, %rax
    leaq (%r9,%rax,8), %rdx   # rdx = A_row

    # Zero the tmp row
    movq %r12, %rcx           # rcx = nj
    andq $-4, %rcx            # vector part count
    xorl %edi, %edi           # j = 0
.Lp1_zero_vec:
    cmpq %rcx, %rdi
    jge .Lp1_zero_scalar_setup
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rdi,8)
    addq $4, %rdi
    jmp .Lp1_zero_vec
.Lp1_zero_scalar_setup:
    movq %r12, %rcx           # full nj
.Lp1_zero_scalar:
    cmpq %rcx, %rdi
    jge .Lp1_zero_done
    movq $0, (%r8,%rdi,8)
    incq %rdi
    jmp .Lp1_zero_scalar
.Lp1_zero_done:

    # k loop: use rdi as k
    xorl %edi, %edi           # k = 0
.Lp1_k:
    cmpq %r13, %rdi
    jge .Lp1_next_i

    # s = alpha * A[i][k]
    movq %rdx, %rax           # rdx = A_row, keep it
    leaq (%rax,%rdi,8), %rax
    vmovsd (%rax), %xmm0
    vmulsd %xmm12, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm2

    # B_row = B + k*nj
    movq %rdi, %rax
    imulq %r12, %rax
    leaq (%r10,%rax,8), %rsi   # rsi = B_row

    # Inner j loop: j = 0 .. nj-1
    movq %r12, %rcx           # rcx = nj
    andq $-4, %rcx            # vector count
    xorl %edi, %edi           # j = 0
.Lp1_inner_vec:
    cmpq %rcx, %rdi
    jge .Lp1_inner_scalar_setup
    vmovupd (%rsi,%rdi,8), %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vmovupd (%r8,%rdi,8), %ymm4
    vaddpd %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rdi,8)
    addq $4, %rdi
    jmp .Lp1_inner_vec
.Lp1_inner_scalar_setup:
    movq %r12, %rcx           # full nj
.Lp1_inner_scalar:
    cmpq %rcx, %rdi
    jge .Lp1_next_k
    vmovsd (%rsi,%rdi,8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vmovsd (%r8,%rdi,8), %xmm4
    vaddsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r8,%rdi,8)
    incq %rdi
    jmp .Lp1_inner_scalar
.Lp1_next_k:
    incq %rdi                  # k++
    jmp .Lp1_k

.Lp1_next_i:
    incq %rbp                  # i++
    jmp .Lp1_i

.Lp2_start:
    # ============ Phase 2: D = beta*D + tmp*C ============
    # Load C and D from stack
    movq 64(%rsp), %r11       # C
    movq 72(%rsp), %rsi       # D

    # Broadcast beta
    vbroadcastsd %xmm13, %ymm3   # ymm3 = beta broadcast

    xorl %ebp, %ebp          # i = 0
.Lp2_i:
    cmpq %rbx, %rbp
    jge .Lp2_done

    # Compute tmp_row = tmp + i*nj
    movq %rbp, %rax
    imulq %r12, %rax
    leaq (%r15,%rax,8), %r8   # r8 = tmp_row

    # Compute D_row = D + i*nl
    movq %rbp, %rax
    imulq %r14, %rax
    leaq (%rsi,%rax,8), %rdx  # rdx = D_row

    # Scale D row by beta
    movq %r14, %rcx           # rcx = nl
    andq $-4, %rcx            # vector count
    xorl %edi, %edi           # l = 0
.Lp2_scale_vec:
    cmpq %rcx, %rdi
    jge .Lp2_scale_scalar_setup
    vmovupd (%rdx,%rdi,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rdi,8)
    addq $4, %rdi
    jmp .Lp2_scale_vec
.Lp2_scale_scalar_setup:
    movq %r14, %rcx           # full nl
.Lp2_scale_scalar:
    cmpq %rcx, %rdi
    jge .Lp2_scale_done
    vmovsd (%rdx,%rdi,8), %xmm4
    vmulsd %xmm13, %xmm4, %xmm4
    vmovsd %xmm4, (%rdx,%rdi,8)
    incq %rdi
    jmp .Lp2_scale_scalar
.Lp2_scale_done:

    # j loop over columns of tmp
    xorl %edi, %edi           # j = 0
.Lp2_j:
    cmpq %r12, %rdi
    jge .Lp2_next_i

    # t = tmp[i][j], broadcast
    vmovsd (%r8,%rdi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C_row = C + j*nl
    movq %rdi, %rax
    imulq %r14, %rax
    leaq (%r11,%rax,8), %r15  # r15 = C_row

    # Inner l loop: l = 0 .. nl-1
    movq %r14, %rcx           # rcx = nl
    andq $-4, %rcx            # vector count
    xorl %ebp, %ebp           # l = 0
.Lp2_inner_vec:
    cmpq %rcx, %rbp
    jge .Lp2_inner_scalar_setup
    vmovupd (%r15,%rbp,8), %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vmovupd (%rdx,%rbp,8), %ymm4
    vaddpd %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rbp,8)
    addq $4, %rbp
    jmp .Lp2_inner_vec
.Lp2_inner_scalar_setup:
    movq %r14, %rcx           # full nl
.Lp2_inner_scalar:
    cmpq %rcx, %rbp
    jge .Lp2_next_j
    vmovsd (%r15,%rbp,8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vmovsd (%rdx,%rbp,8), %xmm4
    vaddsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rdx,%rbp,8)
    incq %rbp
    jmp .Lp2_inner_scalar
.Lp2_next_j:
    incq %rdi                  # j++
    jmp .Lp2_j

.Lp2_next_i:
    incq %rbp                  # i++
    jmp .Lp2_i

.Lp2_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
