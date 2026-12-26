    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12

    # Arguments: rdi=m, rsi=n, rdx=A, rcx=B, xmm0=alpha
    # Save A in rbx (callee-saved), B base in r12? No, r12 is for n&~3.
    # Let's stick closer to the plan but fix register usage.
    # Plan said:
    # rbx and r12 are callee-saved.
    # rbx: column index j (scratch)
    # r12: n & -4 (threshold)
    # But we also need to save A and B bases?
    # rdx and rcx are clobbered in inner loops (imul uses them or we use them for temp addresses).
    # Let's use r13 and r14 for A and B bases to be safe, or just keep them in rdx/rcx if we don't clobber them?
    # In the previous attempt, I used r13/r14. The plan said "A in rdx, B in rcx".
    # The System V ABI says rdx and rcx are caller-saved. So I can use them freely as long as I don't clobber them before I'm done?
    # Wait, I *will* clobber rdx and rcx in the inner loop computations (imul, lea).
    # So I must save A and B pointers.
    # Let's use r13 for A and r14 for B.
    # I need to push/pop them if I use them.
    # The plan only mentioned pushing rbx and r12.
    # Let's push r13 and r14 as well, or just use them and save the original values?
    # Actually, if I use r13 and r14, they are callee-saved, so I MUST preserve them.
    # So I need to push r13, r14, rbx, r12.

    movq    %rdx, %r13      # r13 = A base
    movq    %rcx, %r14      # r14 = B base

    # Broadcast alpha to ymm0
    # Use a stack slot or a register?
    # We can use movsd to a stack location and broadcast from there,
    # or use a scalar register if available.
    # r8, r9, r10, r11, r12, r13, r14 are available.
    # Let's just use a stack slot for simplicity as done in previous attempt,
    # or use xmm1? No, let's stick to the plan or a robust method.
    # Actually, we can broadcast from memory.
    # Let's reuse the stack trick but make sure alignment isn't an issue for vbroadcastsd (it handles unaligned).
    # Or simpler: 
    # movsd %xmm0, (%rsp) ; vbroadcastsd (%rsp), %ymm0
    # But we need space.
    
    # Let's re-evaluate register allocation to minimize pushes.
    # Inputs: m (rdi), n (rsi), A (rdx), B (rcx), alpha (xmm0).
    # We need:
    # - Pointer to A: can use r13
    # - Pointer to B: can use r14
    # - n & ~3: r12
    # - Loop counters: i, k, j
    #   i: r9
    #   k: r11
    #   j: rbx (callee saved)
    # - Base address of B[i] (r8)
    # - Base address of B[k] (r10)
    # - Address of A[k][i] (can compute on fly in rax)
    
    # Callee saved regs to save: rbx, r12, r13, r14.
    pushq   %r13
    pushq   %r14
    pushq   %r12
    pushq   %rbx

    # r12 = n & ~3
    movq    %rsi, %r12
    andq    $-4, %r12

    # Prepare alpha broadcast
    # We can use the stack for this to avoid clobbering a register we might want.
    # Or we can use a general purpose reg? No, vbroadcastsd needs memory.
    # Let's push a stack frame? No, just use the current %rsp area if it's safe?
    # Actually, we can use an aligned stack location.
    # Let's just use a temporary memory location on the stack.
    # To be safe, let's decrement rsp by 16, store alpha, broadcast, restore rsp.
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0
    addq    $16, %rsp

    # Outer loop: i = 0; i < m; i++
    xorl    %r9d, %r9d

.trmm_outer:
    cmpq    %rdi, %r9
    jge     .trmm_done

    # r8 = &B[i][0]
    movq    %r9, %rax
    imulq   %rsi, %rax
    salq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %r8

    # Inner loop: k = i+1; k < m; k++
    leaq    1(%r9), %r11
    cmpq    %rdi, %r11
    jge     .trmm_scale

.trmm_inner:
    # Compute address of A[k][i]
    # A is m x m. Index is k*m + i.
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax
    
    # Broadcast A[k][i] to ymm2
    vbroadcastsd (%rax), %ymm2

    # Vector loop for j
    xorl    %ebx, %ebx

.trmm_vec_inner:
    cmpq    %r12, %rbx
    jge     .trmm_scalar_inner

    # rax = &B[i][j]
    leaq    (%r8,%rbx,8), %rax
    
    # rcx = &B[k][j]
    # B is m x n. Index is k*n + j.
    movq    %r11, %rcx
    imulq   %rsi, %rcx
    addq    %rbx, %rcx
    salq    $3, %rcx
    addq    %r14, %rcx

    # B[i][j..j+3] += A[k][i] * B[k][j..j+3]
    vmovupd (%rax), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rcx), %ymm3, %ymm3
    vmovupd %ymm3, (%rax)

    leaq    4(%rbx), %rbx
    jmp     .trmm_vec_inner

.trmm_scalar_inner:
    # Scalar tail
    movq    %r12, %rbx

.trmm_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .trmm_inner_next

    # rax = &B[i][j]
    leaq    (%r8,%rbx,8), %rax
    
    # rcx = &B[k][j]
    movq    %r11, %rcx
    imulq   %rsi, %rcx
    addq    %rbx, %rcx
    salq    $3, %rcx
    addq    %r14, %rcx

    # B[i][j] += A[k][i] * B[k][j]
    # Load A[k][i] (scalar). It's in ymm2 (low element is correct).
    # We need to multiply B[k][j] by A[k][i].
    # movsd (%rcx), %xmm1
    # vmulsd xmm2 (low part of ymm2?), %xmm1, %xmm1
    # But ymm2 is 256-bit. We can use vextractf128 or just use the low 128 bits if we use vmulsd.
    # vmulsd works on the lower 64 bits of the source XMM register.
    # So we can do:
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1  # xmm2 contains A[k][i] in the low double
    vaddsd  (%rax), %xmm1, %xmm1
    movsd   %xmm1, (%rax)

    leaq    1(%rbx), %rbx
    jmp     .trmm_scalar_loop

.trmm_inner_next:
    leaq    1(%r11), %r11
    cmpq    %rdi, %r11
    jl      .trmm_inner

.trmm_scale:
    # Scale row i by alpha
    # Vector part
    xorl    %ebx, %ebx

.trmm_scale_vec:
    cmpq    %r12, %rbx
    jge     .trmm_scale_scalar

    leaq    (%r8,%rbx,8), %rax
    vmovupd (%rax), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)

    leaq    4(%rbx), %rbx
    jmp     .trmm_scale_vec

.trmm_scale_scalar:
    movq    %r12, %rbx

.trmm_scale_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .trmm_outer_next

    leaq    (%r8,%rbx,8), %rax
    vmulsd  (%rax), %xmm0, %xmm1
    movsd   %xmm1, (%rax)

    leaq    1(%rbx), %rbx
    jmp     .trmm_scale_scalar_loop

.trmm_outer_next:
    leaq    1(%r9), %r9
    jmp     .trmm_outer

.trmm_done:
    popq    %rbx
    popq    %r12
    popq    %r14
    popq    %r13
    vzeroupper
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
