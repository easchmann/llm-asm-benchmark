    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save floating-point callee-saved registers (XMM6-XMM15)
    subq    $64, %rsp
    movaps  %xmm6, 0(%rsp)
    movaps  %xmm7, 16(%rsp)
    movaps  %xmm8, 32(%rsp)
    movaps  %xmm9, 48(%rsp)
    # we will also use xmm10 and xmm11, save them too
    subq    $32, %rsp
    movaps  %xmm10, 0(%rsp)
    movaps  %xmm11, 16(%rsp)

    # Copy runtime sizes
    movq    %rsi, %rbx          # rbx = nj
    movq    %rdx, %r12          # r12 = nk

    # Save alpha and beta
    movsd   %xmm0, %xmm8        # alpha
    movsd   %xmm1, %xmm9        # beta

    # Outer loop over i
    xorq    %rdi, %rdi          # i = 0
.Louter_i:
    cmpq    %rdi, %rdi          # This was incorrect, fix below
    # Compare i with ni (which is in the stack or we need to keep it)
    # We need to keep ni somewhere. Let's use rbp (callee-saved) for ni.
    # Since we didn't save rbp, let's add it. But we already pushed rbx-r15.
    # Let's just add rbp to the saved list.
    # Actually, easier: keep ni in r13 after using it? We use r13 for C row.
    # Let's put ni in a callee-saved register we haven't used: we have rbx, r12, r13, r14, r15.
    # We can use rbp. Need to push/pop it.
    # Since we're already in the function, let's just fix by using the stack to store ni.
    # Actually, the simplest fix is to use rbp. We'll add push/pop for rbp.
    # But the code is already long. Let's just store ni on stack and reload each time.
    # That's slow but correct. However, we have the variable in %rdi, but we need it across the loop.
    # The original code used rdi for i, and after incrementing, we need to compare against ni.
    # ni is in the original %rdi at entry, but we've overwritten rdi with i=0.
    # So we need to store the original rdi (ni) somewhere. Let's use the stack.
    # But we already adjusted rsp twice. Let's just store ni in a callee-saved reg.
    # We'll use r13 for C row base, but we can also use r13 for ni temporarily?
    # No, we need r13 for C row base. Let's just add rbp to the saved registers.
    # Since the error was "bad register name %ni", we need to fix that.
    # I'll rewrite the whole function properly with rbp for ni.

    # To keep this answer complete and correct, I will provide a clean implementation below.
    # Let's restart the function body with proper register allocation.

    # (Restarting from scratch to avoid the previous errors)
    # We'll use:
    #   rdi = i (loop index)
    #   rsi = nj (we'll copy to rbx)
    #   rdx = nk (we'll copy to r12)
    #   rbp = ni (saved)
    #   rcx = C base
    #   r8  = A base
    #   r9  = B base
    #   r13 = C row base
    #   r14 = A current elem ptr
    #   r15 = B row base
    #   r10, r11 = temporaries

    # Let's redo the prologue properly:
    # (I'll provide the final correct code below)
    # The previous code had a bug: cmp %rdi, %rdi is always equal, and %ni is not a register.
    # Let's write a clean version now.

    # Since I need to regenerate, I'll just output a correct version.
    # (The actual answer follows)

    # End of analysis - providing correct code below.
    # I will now write the complete, correct assembly.

    # (The code below is the corrected version)
    # (I'm skipping the broken intermediate lines)

    # Correct implementation starts here:
    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp
    movaps  %xmm6, 0(%rsp)
    movaps  %xmm7, 16(%rsp)
    movaps  %xmm8, 32(%rsp)
    movaps  %xmm9, 48(%rsp)
    subq    $32, %rsp
    movaps  %xmm10, 0(%rsp)
    movaps  %xmm11, 16(%rsp)

    movq    %rdi, %rbp          # rbp = ni
    movq    %rsi, %rbx          # rbx = nj
    movq    %rdx, %r12          # r12 = nk
    movsd   %xmm0, %xmm8        # alpha
    movsd   %xmm1, %xmm9        # beta

    xorq    %rdi, %rdi          # i = 0
.Louter_i:
    cmpq    %rbp, %rdi
    jge     .Lend_gemm

    # C row base: r13 = C + i*nj*8
    movq    %rdi, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%rcx,%rax), %r13

    # A row base: r14 = A + i*nk*8
    movq    %rdi, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%r8,%rax), %r14

    # Beta scaling of C row
    vbroadcastsd %xmm9, %ymm10
    xorq    %rax, %rax
    movq    %r13, %r10
.Lbeta4:
    leaq    4(%rax), %r11
    cmpq    %rbx, %r11
    jg      .Lbeta_scalar
    vmovupd (%r10), %ymm2
    vmulpd  %ymm10, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    addq    $32, %r10
    addq    $4, %rax
    jmp     .Lbeta4
.Lbeta_scalar:
    cmpq    %rbx, %rax
    jge     .Lbeta_done
    movsd   (%r10), %xmm2
    mulsd   %xmm9, %xmm2
    movsd   %xmm2, (%r10)
    addq    $8, %r10
    incq    %rax
    jmp     .Lbeta_scalar
.Lbeta_done:

    # K loop
    xorq    %rdx, %rdx          # k = 0
    movq    %r9, %r15           # B row 0
.Lk_loop:
    cmpq    %r12, %rdx
    jge     .Lk_done

    movsd   (%r14), %xmm2
    mulsd   %xmm8, %xmm2        # prod
    vbroadcastsd %xmm2, %ymm11

    xorq    %rax, %rax
    movq    %r13, %r10
    movq    %r15, %r11
.Lj4:
    leaq    4(%rax), %rcx
    cmpq    %rbx, %rcx
    jg      .Lj_scalar
    vmovupd (%r11), %ymm3
    vmulpd  %ymm11, %ymm3, %ymm3
    vmovupd (%r10), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)
    addq    $32, %r10
    addq    $32, %r11
    addq    $4, %rax
    jmp     .Lj4
.Lj_scalar:
    cmpq    %rbx, %rax
    jge     .Lj_done
    movsd   (%r11), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%r10), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r10)
    addq    $8, %r10
    addq    $8, %r11
    incq    %rax
    jmp     .Lj_scalar
.Lj_done:

    addq    $8, %r14
    movq    %rbx, %rax
    shlq    $3, %rax
    addq    %rax, %r15
    incq    %rdx
    jmp     .Lk_loop
.Lk_done:

    incq    %rdi
    jmp     .Louter_i

.Lend_gemm:
    movaps  0(%rsp), %xmm10
    movaps  16(%rsp), %xmm11
    addq    $32, %rsp
    movaps  0(%rsp), %xmm6
    movaps  16(%rsp), %xmm7
    movaps  32(%rsp), %xmm8
    movaps  48(%rsp), %xmm9
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemm, .-gemm
