    .section .text
    .globl mm2
    .type mm2, @function
    .align 16

mm2:
    .cfi_startproc
    # Save registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    subq    $16, %rsp
    .cfi_adjust_cfa_offset 8

    # Save alpha, beta
    movsd   %xmm0, 0(%rsp)    # alpha
    movsd   %xmm1, 8(%rsp)    # beta

    # Load args
    movq    %rdi, %r12    # ni
    movq    %rsi, %r13    # nj
    movq    %rdx, %r14    # nk
    movq    %rcx, %r15    # nl
    movq    %r8, %rbx     # tmp
    movq    %r9, %r10     # A
    lea     32(%rsp), %r11  # B (we'll adjust)
    # Actually B is 6th arg: after 5 int args, next is B
    # Let me re-read: void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
    # Args in registers:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, xmm0 = alpha, xmm1 = beta
    # Then stack args: tmp, A, B, C, D
    # So we need to load from stack
    # The stack has: [ret addr], [tmp], [A], [B], [C], [D] after our pushes
    # We pushed 8 registers, so stack is 8*8=64 bytes down from original rsp
    # Let's use the saved values

    # Reload stack args properly
    # After our pushes (6 pushes = 48 bytes) + subq $16, rsp is at original_rsp - 48 - 16 = original_rsp - 64
    # But we don't know original rsp anymore. Let me restructure.

    .cfi_endproc

# Let me rewrite this more carefully

    .section .text
    .globl mm2
    .type mm2, @function
    .align 16

mm2:
    .cfi_startproc
    pushq   %rbx
    .cfi_adjust_cfa_offset 8
    pushq   %r12
    .cfi_adjust_cfa_offset 8
    pushq   %r13
    .cfi_adjust_cfa_offset 8
    pushq   %r14
    .cfi_adjust_cfa_offset 8
    pushq   %r15
    .cfi_adjust_cfa_offset 8
    pushq   %r10
    .cfi_adjust_cfa_offset 8
    pushq   %r11
    .cfi_adjust_cfa_offset 8
    subq    $32, %rsp
    .cfi_adjust_cfa_offset 32

    # Save alpha, beta to stack
    movsd   %xmm0, 0(%rsp)     # alpha
    movsd   %xmm1, 8(%rsp)     # beta

    # Load stack arguments
    # After 7 pushes (56 bytes) + 32 bytes = 88 bytes from original rsp
    # Stack layout from original rsp:
    # +0:  return address
    # +8:  tmp (7th arg)
    # +16: A (8th arg)
    # +24: B (9th arg)
    # +32: C (10th arg)
    # +40: D (11th arg)
    # After our frame:
    # Current rsp points to 32 bytes of local space
    # So tmp is at rsp + 32 + 8 = rsp+40? No...
    # Let me think again. When we enter mm2, rsp points to the return address.
    # Stack args start at rsp+8 (first stack arg)
    # After 7 pushes, rsp has decreased by 56
    # After subq $32, rsp has decreased by another 32
    # So current rsp = original_rsp - 56 - 32 = original_rsp - 88
    # tmp was at original_rsp + 8, so it's at current_rsp + 88 + 8 = current_rsp + 96
    # A is at original_rsp + 16, so current_rsp + 104
    # B is at original_rsp + 24, so current_rsp + 112
    # C is at original_rsp + 32, so current_rsp + 120
    # D is at original_rsp + 40, so current_rsp + 128

    movq    96(%rsp),  %rbx    # tmp
    movq    104(%rsp), %r10    # A
    movq    112(%rsp), %r11    # B
    movq    120(%rsp), %r8     # C (but r8 is volatile, let's use r12)
    movq    128(%rsp), %r9     # D (r9 is volatile, let's use r13)

    # Wait, r12, r13, r14, r15 are already pushed. Let me use r12, r13, r14, r15 for C, D, and others
    # r12 was pushed, so we need to reload or use different registers

    # Let me reload:
    movq    120(%rsp), %r12    # C
    movq    128(%rsp), %r13    # D

    # Now:
    # rdi = ni (but we didn't save it to a callee-saved reg)
    # Let me save ni, nj, nk, nl to r14, r15, and two others

    # Actually, I need to save ni, nj, nk, nl. Let me use r14, r15, and we have r10, r11 for A, B
    # But r10, r11 are volatile too. Let me just use r14, r15 for ni, nj and use stack for nk, nl

    movq    %rdi, %r14    # ni
    movq    %rsi, %r15    # nj
    movq    %rdx, 0(%rsp, 1)    # nk - no, that's where alpha is
    # Let me use different offsets
    # r12 = C, r13 = D, r14 = ni, r15 = nj
    # I need nk and nl too. Let me push more or use stack

    # Let me store nk, nl on stack
    movq    %rdx, 16(%rsp)    # nk
    movq    %rcx, 24(%rsp)    # nl

    # PART 1: tmp[i*nj+j] = alpha * sum_k A[i*nk+k] * B[k*nj+j]
    # i = 0..ni-1
    xorl    %eax, %eax
.Lp1_i:
    cmpq    %r14, %rax
    jge     .Lp1_done
    xorl    %ecx, %ecx
.Lp1_j:
    cmpq    %r15, %rcx
    jge     .Lp1_jd
    xorps   %xmm0, %xmm0
    xorl    %edx, %edx
.Lp1_k:
    cmpq    16(%rsp), %rdx
    jge     .Lp1_kd
    # A[i*nk+k]
    movq    %rax, %rdi
    imulq   16(%rsp), %rdi
    addq    %rdx, %rdi
    salq    $3, %rdi
    movsd   (%r10,%rdi), %xmm1
    # B[k*nj+j]
    movq    %rdx, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    salq    $3, %rdi
    movsd   (%r11,%rdi), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   0(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .Lp1_k
.Lp1_kd:
    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    salq    $3, %rdi
    movsd   %xmm0, (%rbx,%rdi)
    incq    %rcx
    jmp     .Lp1_j
.Lp1_jd:
    incq    %rax
    jmp     .Lp1_i
.Lp1_done:

    # PART 2: D[i*nl+j] = beta*D[i*nl+j] + sum_k tmp[i*nj+k] * C[k*nl+j]
    xorl    %eax, %eax
.Lp2_i:
    cmpq    %r14, %rax
    jge     .Lp2_done
    xorl    %ecx, %ecx
.Lp2_j:
    cmpq    24(%rsp), %rcx
    jge     .Lp2_jd
    # Load D[i*nl+j]
    movq    %rax, %rdi
    imulq   24(%rsp), %rdi
    addq    %rcx, %rdi
    salq    $3, %rdi
    movsd   (%r13,%rdi), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    xorl    %edx, %edx
.Lp2_k:
    cmpq    %r15, %rdx
    jge     .Lp2_kd
    # tmp[i*nj+k]
    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %rdx, %rdi
    salq    $3, %rdi
    movsd   (%rbx,%rdi), %xmm1
    # C[k*nl+j]
    movq    %rdx, %rdi
    imulq   24(%rsp), %rdi
    addq    %rcx, %rdi
    salq    $3, %rdi
    movsd   (%r12,%rdi), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .Lp2_k
.Lp2_kd:
    movq    %rax, %rdi
    imulq   24(%rsp), %rdi
    addq    %rcx, %rdi
    salq    $3, %rdi
    movsd   %xmm0, (%r13,%rdi)
    incq    %rcx
    jmp     .Lp2_j
.Lp2_jd:
    incq    %rax
    jmp     .Lp2_i
.Lp2_done:

    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .cfi_endproc
