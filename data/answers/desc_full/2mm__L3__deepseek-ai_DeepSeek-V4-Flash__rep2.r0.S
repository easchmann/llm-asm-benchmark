.section .rodata
.LC0:
    .long 0x3ff00000, 0x3ff00000, 0x3ff00000, 0x3ff00000   # 1.0 (for potential use, unused here)

.text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $64, %rsp          # local storage for loop indices and temps

    # Arguments: 
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8  = tmp, r9  = A
    # 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D (after push+sub will adjust)
    # For accessing stack args after pushes: 8*2 + 8 = offset: 
    # Actually: original stack: rbp at top, return addr at 8(%rbp), first stack arg at 16(%rbp)
    # after pushq %rbp (8) + mov %rsp,%rbp, but we pushed 5 more regs (40 bytes) => need +40 to all stack args.
    movq  16(%rbp), %r10     # B
    movq  24(%rbp), %r11     # C
    movq  32(%rbp), %rbx     # D

    # Store some sizes to locals for reuse
    movq %rdi, -8(%rbp)      # ni
    movq %rsi, -16(%rbp)     # nj
    movq %rdx, -24(%rbp)     # nk
    movq %rcx, -32(%rbp)     # nl

    # ---- Step 1: tmp = A * B (alpha scale later? Actually compute tmp = A*B, then multiply by alpha before next multiply)
    # We'll do: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] to combine.
    # Loop over i (0..ni-1), j (0..nj-1), accumulate over k.

    movq -8(%rbp), %rax     # ni
    xorl %r12d, %r12d       # i = 0
.Li_loop:
    cmpq %rax, %r12
    jge .Li_done
    # for i: ptrA = A + i*nk
    movq -24(%rbp), %rcx   # nk
    imulq %r12, %rcx
    leaq (%r9,%rcx,8), %r13   # A row pointer

    xorl %r14d, %r14d       # j = 0
.Lj_loop:
    cmpq -16(%rbp), %r14
    jge .Lj_done
    # tmp[i][j] = 0.0 and compute dot product
    leaq (%r8,%r12,8), %r15   # tmp row ptr: tmp + i*nj
    movq -16(%rbp), %rax
    imulq %r12, %rax
    leaq (%r8,%rax,8), %r15    # tmp[i] start

    movq %r14, %rax
    imulq $8, %rax
    addq %r15, %rax
    movq %rax, -40(%rbp)      # address of tmp[i][j]

    xorpd %xmm2, %xmm2       # sum = 0.0

    xorl %r15d, %r15d        # k = 0
.Lk_loop:
    cmpq -24(%rbp), %r15
    jge .Lk_done
    # load A[i][k] and B[k][j]
    movq -24(%rbp), %rax
    imulq %r12, %rax
    addq %r15, %rax
    leaq (%r9,%rax,8), %rcx
    movsd (%rcx), %xmm3      # A[i][k]

    movq -16(%rbp), %rax
    imulq %r15, %rax
    addq %r14, %rax
    leaq (%r10,%rax,8), %rcx
    movsd (%rcx), %xmm4      # B[k][j]

    mulsd %xmm3, %xmm4       # A*B
    addsd %xmm4, %xmm2       # sum +=

    incq %r15
    jmp .Lk_loop
.Lk_done:
    # scale by alpha
    mulsd %xmm0, %xmm2
    movq -40(%rbp), %rax
    movsd %xmm2, (%rax)       # tmp[i][j] = alpha * dot

    incq %r14
    jmp .Lj_loop
.Lj_done:
    incq %r12
    jmp .Li_loop
.Li_done:

    # ---- Step 2: D = beta*D + tmp * C  (tmp is ni x nj, C is nj x nl)
    # Loop i (0..ni-1), l (0..nl-1):
    # D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]

    xorl %r12d, %r12d    # i
.Li2_loop:
    cmpq -8(%rbp), %r12
    jge .Li2_done
    xorl %r14d, %r14d    # l
.Ll_loop:
    cmpq -32(%rbp), %r14
    jge .Ll_done

    # pointer to D[i][l]
    movq -32(%rbp), %rax
    imulq %r12, %rax
    addq %r14, %rax
    leaq (%rbx,%rax,8), %rcx   # D addr
    movsd (%rcx), %xmm3        # D[i][l]

    mulsd %xmm1, %xmm3          # beta*D[i][l]

    # sum_j = 0
    xorpd %xmm4, %xmm4

    xorl %r15d, %r15d    # j
.Lj2_loop:
    cmpq -16(%rbp), %r15
    jge .Lj2_done
    # tmp[i][j]
    movq -16(%rbp), %rax
    imulq %r12, %rax
    addq %r15, %rax
    leaq (%r8,%rax,8), %rcx
    movsd (%rcx), %xmm5        # tmp[i][j]

    # C[j][l]
    movq -32(%rbp), %rax
    imulq %r15, %rax
    addq %r14, %rax
    leaq (%r11,%rax,8), %rcx
    movsd (%rcx), %xmm6        # C[j][l]

    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4

    incq %r15
    jmp .Lj2_loop
.Lj2_done:
    addsd %xmm4, %xmm3          # beta*D + sum
    # store back to D
    movq -32(%rbp), %rax
    imulq %r12, %rax
    addq %r14, %rax
    leaq (%rbx,%rax,8), %rcx
    movsd %xmm3, (%rcx)

    incq %r14
    jmp .Ll_loop
.Ll_done:
    incq %r12
    jmp .Li2_loop
.Li2_done:

    # Epilogue
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
