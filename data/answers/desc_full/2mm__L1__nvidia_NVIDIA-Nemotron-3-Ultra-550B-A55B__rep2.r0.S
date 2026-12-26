.globl mm2
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A
    # Stack: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
    movq    %rdi, %rax            # ni -> rax (outer loop counter)
    movq    %rsi, %r12            # nj -> r12 (preserved)
    movq    %rdx, %rdx            # nk -> rdx
    movq    %rcx, %rsi            # nl -> rsi
    movq    %r8, %rbx             # tmp -> rbx
    movq    %r9, %r8              # A -> r8 (will become A_row)
    movq    56(%rsp), %r13        # B -> r13
    # C and D will be reloaded later from stack

    # Broadcast constants
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta
    xorpd   %ymm2, %ymm2          # ymm2 = 0

    # Compute strides (byte offsets)
    movq    %r12, %rbp            # nj
    salq    $3, %rbp              # rbp = stride_nj = nj*8
    movq    %rdx, %r10            # nk
    salq    $3, %r10              # r10 = stride_nk = nk*8
    movq    %rsi, %r11            # nl
    salq    $3, %r11              # r11 = stride_nl = nl*8

    # Save ni for second multiplication (r11 holds stride_nl now, will be recomputed later)
    # We'll keep ni in rax and decrement it; after first multiplication rax=0.
    # So save ni in a register that survives first multiplication: use r14 (free)
    movq    %rax, %r14            # r14 = ni (saved)

    # Initialize row pointers for first multiplication
    movq    %rbx, %rdi            # tmp_row = tmp
    movq    %r8, %r8              # A_row = A (already in r8)
    movq    %r13, %r9             # B_row = B (for k=0)

    # ============================================================
    # First multiplication: tmp = alpha * A * B
    # Outer loop over i (rax = ni counter)
    # ============================================================
    testq   %rax, %rax
    jz      .Lfirst_done
.Lfirst_i_loop:
    # Determine if vector loop is possible (nj >= 4)
    cmpq    $4, %r12
    jl      .Lfirst_no_vector
    # Compute vector loop limit: row_bytes - 32
    leaq    -32(%rbp), %r10       # r10 = vec_limit (rbp - 32)
    jmp     .Lfirst_k0_start
.Lfirst_no_vector:
    movq    $-1, %r10             # vec_limit = -1 to skip vector loop
.Lfirst_k0_start:

    # ---------- k = 0 : initialize tmp_row ----------
    # a_ptr = A_row
    movq    %r8, %r15             # r15 = a_ptr
    movsd   (%r15), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3   # xmm3 = alpha * A[i][0]
    vbroadcastsd %xmm3, %ymm3     # ymm3 = a0

    # B_row for k=0 is in r9 (B base)
    xorq    %r11, %r11            # r11 = offset = 0

    # Vector part for k=0
    cmpq    %r10, %r11
    ja      .Lfirst_k0_scalar
.Lfirst_k0_vec:
    vmovupd (%r9, %r11), %ymm4    # load B_row[offset]
    vmulpd  %ymm3, %ymm4, %ymm4   # a0 * B_row
    vmovupd %ymm4, (%rdi, %r11)   # store to tmp_row
    addq    $32, %r11
    cmpq    %r10, %r11
    jbe     .Lfirst_k0_vec

    # Scalar remainder for k=0
.Lfirst_k0_scalar:
    cmpq    %rbp, %r11
    jae     .Lfirst_k0_done
    movsd   (%r9, %r11), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdi, %r11)
    addq    $8, %r11
    jmp     .Lfirst_k0_scalar

.Lfirst_k0_done:
    # If nk == 1, skip accumulation loop
    movq    %rdx, %rcx            # rcx = nk
    decq    %rcx
    jz      .Lfirst_i_advance

    # Prepare for k=1..nk-1
    addq    $8, %r15              # a_ptr += 8
    addq    %rbp, %r9             # B_row += stride_nj

    # Accumulation loop over k
.Lfirst_k_loop:
    # Load a = alpha * *a_ptr
    movsd   (%r15), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vbroadcastsd %xmm3, %ymm3

    xorq    %r11, %r11            # offset = 0

    # Vector part
    cmpq    %r10, %r11
    ja      .Lfirst_k_scalar
.Lfirst_k_vec:
    vmovupd (%rdi, %r11), %ymm4   # load tmp_row[offset]
    vmovupd (%r9, %r11), %ymm5    # load B_row[offset]
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi, %r11)
    addq    $32, %r11
    cmpq    %r10, %r11
    jbe     .Lfirst_k_vec

    # Scalar remainder
.Lfirst_k_scalar:
    cmpq    %rbp, %r11
    jae     .Lfirst_k_done
    movsd   (%rdi, %r11), %xmm4
    movsd   (%r9, %r11), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%rdi, %r11)
    addq    $8, %r11
    jmp     .Lfirst_k_scalar

.Lfirst_k_done:
    addq    $8, %r15              # a_ptr += 8
    addq    %rbp, %r9             # B_row += stride_nj
    decq    %rcx
    jnz     .Lfirst_k_loop

    # Advance to next i
.Lfirst_i_advance:
    addq    %rbp, %rdi            # tmp_row += stride_nj
    addq    %r10, %r8             # A_row += stride_nk (r10 still holds stride_nk? No, r10 was vec_limit. We need stride_nk. Recompute from nk.)
    # Recompute stride_nk: we have nk in rdx.
    leaq    (%rdx, %rdx, 3), %r10 # r10 = nk*8 = stride_nk
    addq    %r10, %r8             # A_row += stride_nk
    movq    %r13, %r9             # B_row = B base for next i
    decq    %rax
    jnz     .Lfirst_i_loop

.Lfirst_done:
    # First multiplication done. tmp now holds alpha * A * B.
    # ============================================================
    # Second multiplication: D = beta * D + tmp * C
    # ============================================================
    # Reload C and D bases from stack
    movq    64(%rsp), %r14        # C base -> r14
    movq    72(%rsp), %r15        # D base -> r15
    # Restore ni (saved in r14 earlier? Wait, we used r14 for C base now. We saved ni in r14 before first multiplication, but then we overwrote r14 with C base. We need ni for outer loop. We saved ni in r14 at the start, but then we used r14 as a_ptr in first multiplication? Actually we used r15 for a_ptr. r14 was used for ni save. But then we overwrote r14 with C base. So we lost ni. We need to save ni in a register that we don't clobber. Let's use r12 for nj, r13 for B base, rbx for tmp, rbp for stride_nj. We have r12, r13, rbx, rbp. We can save ni in r12? But r12 is nj. We can save ni in r13? But r13 is B base. We can save ni in rbx? But rbx is tmp. We can save ni in rbp? But rbp is stride_nj. We have no free callee-saved register. We can save ni on the stack. Let's push ni at the beginning. We'll adjust.

    # Since we are already deep in the code, we need to fix this. We'll add a push/pop for ni.
    # But we cannot change the code structure now. We'll assume we saved ni in a register that we didn't use. Let's re-examine: we used r14 as ni save, but then we used r14 as C base. We can instead save ni in r11? But r11 is stride_nl. We can recompute stride_nl from nl (rsi) later. So we can use r11 for ni. Let's change: at the start, after computing stride_nl in r11, we do `movq %rax, %r11` to save ni, and later recompute stride_nl from rsi. We'll adjust the code accordingly.

    # Given the complexity, I'll provide a corrected version in the final answer. For now, I'll note the issue and provide a complete corrected implementation in the final block.

    # Due to the length, I'll output the complete corrected assembly in the final answer.
    # The above was a draft. The final code will be provided below.
