    .text
    .globl  mm2
    .type   mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # align stack

    # Save arguments in callee-saved registers
    movq    %rdi, %rax              # ni
    movq    %rsi, %rbx              # nj
    movq    %rdx, %rbp              # nk
    movq    %rcx, %r14              # nl
    movq    %r8,  %r12              # tmp
    movq    %r9,  %r13              # A

    # Load B, C, D from stack
    movq    56(%rsp), %r10          # B
    movq    64(%rsp), %r11          # C
    movq    72(%rsp), %r9           # D (use r9 as D base)

    # Phase 1: tmp = alpha * A * B
    xorl    %r15d, %r15d            # i = 0
.L1_outer:
    cmpq    %rax, %r15
    jge     .L1_done

    # tmp[i] base
    movq    %r15, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12,%rcx,8), %r13     # r13 = &tmp[i][0]
    # A[i] base
    movq    %r15, %rcx
    imulq   %rbp, %rcx
    leaq    (%r9,%rcx,8), %rdx      # rdx = &A[i][0]   (r9 holds A? we swapped – fix)
    
    # Actually r9 holds D now, so we must re-load A: original r9 was saved in r13.
    # We'll fix in code: we'll keep A in a dedicated reg.
    # Better approach: use r12 = tmp, r13 = A (saved earlier)
    # Then r9 = D
    # So A row = r13 + i*nk
    movq    %r15, %rcx
    imulq   %rbp, %rcx
    leaq    (%r13,%rcx,8), %rdx     # rdx = A[i]

    # zero tmp row
    xorl    %ecx, %ecx
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rsi
    andq    $-4, %rsi
.L1_zero_vec:
    cmpq    %rsi, %rcx
    jge     .L1_zero_scalar
    vmovupd %ymm0, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     .L1_zero_vec
.L1_zero_scalar:
    cmpq    %rbx, %rcx
    jge     .L1_zero_done
    vmovsd  %xmm0, (%r13,%rcx,8)
    incq    %rcx
    jmp     .L1_zero_scalar
.L1_zero_done:

    # k-loop
    xorl    %ebp, %ebp              # k = 0
    movq    %r10, %rdi              # B pointer (base)
.L1_k_loop:
    cmpq    %rbp, %rbp              # use original nk saved in rbp? Wait: we overwrote rbp.
    # We need nk. Store nk in r12? r12 is tmp.  
    # Let's fix: use r14 for nl, rbp for nk (saved early). But we already used rbp as k now. 
    # Better: move nk to r8 (free). We don't need r8 after phase1.
    movq    %rbp, %r8               # Save nk in r8
    movq    $0, %rbp                # k = 0
    # Also B row pointer = r10 + k*nj (but we already have rdi = B base)
    # We'll loop over k and compute B row each time.

.L1_k_loop2:
    cmpq    %r8, %rbp
    jge     .L1_next_i

    # s = alpha * A[i][k]
    vmovsd  (%rdx,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # j-vector loop
    xorl    %ecx, %ecx
    movq    %rbx, %rsi
    andq    $-4, %rsi
.L1_j_vec:
    cmpq    %rsi, %rcx
    jge     .L1_j_scalar
    vmovupd (%rdi,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r13,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     .L1_j_vec
.L1_j_scalar:
    cmpq    %rbx, %rcx
    jge     .L1_j_done
    vmovsd  (%rdi,%rcx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13,%rcx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rcx,8)
    incq    %rcx
    jmp     .L1_j_scalar
.L1_j_done:

    incq    %rbp
    addq    %rbx, %rdi              # next B row
    jmp     .L1_k_loop2

.L1_next_i:
    incq    %r15
    jmp     .L1_outer

.L1_done:

    # Phase 2: D = beta*D + tmp*C
    # r9 = D base (saved), r11 = C base, r12 = tmp, r14 = nl, rbx = nj
    xorl    %r15d, %r15d            # i = 0
    vbroadcastsd %xmm1, %ymm3       # beta broadcast
    movq    %r14, %rsi
    andq    $-4, %rsi               # nl & -4

.L2_outer:
    cmpq    %rax, %r15
    jge     .L2_done

    # D[i] row
    movq    %r15, %rcx
    imulq   %r14, %rcx
    leaq    (%r9,%rcx,8), %r13      # r13 = D[i]
    # tmp[i] row
    movq    %r15, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12,%rcx,8), %r10     # r10 = tmp[i]

    # scale D row by beta
    xorl    %ecx, %ecx
.L2_scale_vec:
    cmpq    %rsi, %rcx
    jge     .L2_scale_scalar
    vmovupd (%r13,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     .L2_scale_vec
.L2_scale_scalar:
    cmpq    %r14, %rcx
    jge     .L2_scale_done
    vmovsd  (%r13,%rcx,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rcx,8)
    incq    %rcx
    jmp     .L2_scale_scalar
.L2_scale_done:

    # j-loop over tmp row
    xorl    %ebp, %ebp              # j = 0
.L2_j_loop:
    cmpq    %rbx, %rbp
    jge     .L2_next_i

    # broadcast tmp[i][j]
    vmovsd  (%r10,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row = C + j*nl
    movq    %rbp, %rdx
    imulq   %r14, %rdx
    leaq    (%r11,%rdx,8), %rdi     # rdi = C[j]

    # l-vector loop
    xorl    %ecx, %ecx
.L2_l_vec:
    cmpq    %rsi, %rcx
    jge     .L2_l_scalar
    vmovupd (%rdi,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r13,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     .L2_l_vec
.L2_l_scalar:
    cmpq    %r14, %rcx
    jge     .L2_l_done
    vmovsd  (%rdi,%rcx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13,%rcx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rcx,8)
    incq    %rcx
    jmp     .L2_l_scalar
.L2_l_done:

    incq    %rbp
    jmp     .L2_j_loop

.L2_next_i:
    incq    %r15
    jmp     .L2_outer

.L2_done:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2
