.section .text
.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers, set up stack frame
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save tmp (7th arg) and A (8th arg) before overwriting R8/R9
    movq    %r8, %rbx          # tmp base
    movq    %r9, %rbp          # A base

    # Load stack arguments: B (9th), C (10th), D (11th)
    # After 6 pushes, they are at 56(%rsp), 64(%rsp), 72(%rsp)
    movq    56(%rsp), %r10     # B base
    movq    64(%rsp), %r11     # C base
    movq    72(%rsp), %r8      # D base

    subq    $56, %rsp          # allocate stride storage (keeps 16-byte alignment)

    # Integer arguments -> callee-saved
    movq    %rdi, %r12         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movq    %rcx, %r15         # nl

    # Scalar arguments -> XMM8/XMM9 (callee-saved low halves)
    vmovsd  %xmm0, %xmm8       # alpha
    vmovsd  %xmm1, %xmm9       # beta

    # ------------------------------------------------------------
    # Pre-compute strides (bytes) and store on stack
    # ------------------------------------------------------------
    # stride_A  = nk * 8
    movq    %r14, %rax
    salq    $3, %rax
    movq    %rax, 0(%rsp)

    # stride_B  = nj * 8
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, 8(%rsp)

    # stride_tmp = nj * 8  (same as stride_B)
    movq    %rax, 16(%rsp)

    # stride_C  = nl * 8
    movq    %r15, %rax
    salq    $3, %rax
    movq    %rax, 24(%rsp)

    # stride_D  = nl * 8
    movq    %rax, 32(%rsp)

    # ------------------------------------------------------------
    # Phase 1: tmp = alpha * A * B   (ni x nj)
    # ------------------------------------------------------------
    # Registers used in Phase 1:
    #   R8  = current A row pointer (initially A base)
    #   R11 = current tmp row pointer (initially tmp base)
    #   R10 = B base (constant)
    #   R9  = stride_A
    #   RSI = stride_B (also stride_tmp)
    #   RAX = i loop counter
    #   RCX = j_vec loop counter (step 4)
    #   RDX = k loop counter
    #   YMM0 = accumulator
    #   YMM1 = broadcast A[i,k]
    #   YMM2 = B vector (4 doubles)
    #   YMM3 = broadcast alpha

    movq    %rbp, %r8          # A_row_ptr = A base
    movq    %rbx, %r11         # tmp_row_ptr = tmp base
    movq    0(%rsp), %r9       # stride_A
    movq    8(%rsp), %rsi      # stride_B / stride_tmp

    xorq    %rax, %rax         # i = 0
.L_p1_outer:
    cmpq    %r12, %rax
    jge     .L_p1_outer_done

    # Vector loop over j (4 doubles per iteration)
    xorq    %rcx, %rcx         # j_vec = 0
    movq    %r13, %rdi         # nj (limit)
    andq    $-4, %rdi          # nj_vec = nj & ~3
.L_p1_vec:
    cmpq    %rdi, %rcx
    jge     .L_p1_vec_done

    vxorpd  %ymm0, %ymm0, %ymm0        # accumulator = 0

    xorq    %rdx, %rdx         # k = 0
.L_p1_k:
    cmpq    %r14, %rdx
    jge     .L_p1_k_done

    # Load A[i,k] (scalar) and broadcast
    vmovsd  (%r8,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Load B[k, j_vec:j_vec+3] (4 doubles)
    # B address = B_base + k*stride_B + j_vec*8
    leaq    (%r10,%rdx,8), %rdi        # temporary: B_base + k*8? Wait, stride_B is not 8.
    # Actually stride_B = nj*8. So B[k, j] = B_base + k*stride_B + j*8.
    # We have stride_B in %rsi. Compute address: %r10 + %rdx*%rsi + %rcx*8? Can't do scaled index with register stride.
    # We'll compute B_row_ptr = B_base + k*stride_B once per k iteration.
    # But we are inside k loop. We can maintain a B_row_ptr register.
    # Let's restructure: before k loop, set B_row_ptr = B_base. Inside k loop, use B_row_ptr + j_vec*8, then add stride_B to B_row_ptr.
    # We need an extra register for B_row_ptr. We have RDI free? We used RDI for nj_vec. We can use RDI for B_row_ptr.
    # Let's adjust: before k loop, mov %r10, %rdi (B_row_ptr). Then inside k loop, load from (%rdi,%rcx,8). After load, add %rsi to %rdi.
    # We'll need to move the nj_vec limit to another register or stack. We can keep nj_vec in %rdi? No, we need B_row_ptr.
    # Let's keep nj_vec in %r15? But %r15 is nl. We can spill nj_vec to stack or use a register not used in k loop.
    # We have %rbp (A base) but we are using %r8 for A_row_ptr. %rbp is free? Actually %rbp is callee-saved and holds A base, but we have %r8 as current A row. %rbp is not used in Phase 1. We can use %rbp for B_row_ptr.
    # But %rbp is callee-saved, we can use it as temporary. However, we must restore it at the end. It already holds A base, which we don't need after setting %r8. So we can use %rbp as B_row_ptr.
    # Let's do: before k loop, mov %r10, %rbp (B_row_ptr). Then inside k loop, load from (%rbp,%rcx,8). Then add %rsi to %rbp.
    # But careful: %rbp is used in epilogue? We'll restore it from saved value? We pushed %rbp at start, so we can modify it freely.
    # However, we also need A_row_ptr in %r8. That's fine.
    # So we'll use %rbp for B_row_ptr.

    # We'll need to adjust the code above. Let's rewrite the k loop with this approach.

    # We'll jump to a label where we set up B_row_ptr.
    jmp     .L_p1_k_setup

.L_p1_k_loop:
    # B_row_ptr is in %rbp
    vmovupd (%rbp,%rcx,8), %ymm2     # load 4 doubles from B

    vfmadd231pd %ymm1, %ymm2, %ymm0  # acc += A[i,k] * B[k, j_vec:j_vec+3]

    addq    %rsi, %rbp               # B_row_ptr += stride_B
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .L_p1_k_loop

.L_p1_k_done:
    # Multiply accumulator by alpha
    vbroadcastsd %xmm8, %ymm3        # broadcast alpha
    vmulpd  %ymm3, %ymm0, %ymm0

    # Store to tmp
    vmovupd %ymm0, (%r11,%rcx,8)

    addq    $4, %rcx                 # j_vec += 4
    jmp     .L_p1_vec

.L_p1_k_setup:
    movq    %r10, %rbp               # B_row_ptr = B base
    xorq    %rdx, %rdx               # k = 0
    jmp     .L_p1_k_loop

.L_p1_vec_done:
    # Scalar remainder for j = nj_vec .. nj-1
    movq    %r13, %rdi               # nj
    subq    %rcx, %rdi               # remaining count
    jz      .L_p1_scalar_done
    movq    %rcx, %rdx               # j_rem = j_vec
.L_p1_scalar:
    # scalar dot product
    vxorpd  %xmm0, %xmm0, %xmm0      # scalar accumulator
    xorq    %rsi, %rsi               # k = 0
.L_p1_scalar_k:
    cmpq    %r14, %rsi
    jge     .L_p1_scalar_k_done
    vmovsd  (%r8,%rsi,8), %xmm1      # A[i,k]
    vmulsd  (%r10,%rsi,8), %xmm1, %xmm1  # A[i,k] * B[k,j_rem]? Wait, B address: B_base + k*stride_B + j_rem*8.
    # We don't have B_row_ptr now. We can compute address: %r10 + %rsi*stride_B + %rdx*8.
    # Since stride_B is in %rsi? No, %rsi is k. Stride_B is in register? We stored stride_B in %rsi earlier but now %rsi is k. We have stride_B on stack at 8(%rsp). We can load it or keep in a register.
    # Let's keep stride_B in a register throughout Phase 1. We used %rsi for stride_B, but now we need it for k. We can use another register for k, e.g., %rdi? But %rdi used for nj_vec. We can use %r9? %r9 is stride_A. We can use %r10? %r10 is B base. We can use %r11? %r11 is tmp_row_ptr. We can use %r12? %r12 is ni. We can use %r13? %r13 is nj. We can use %r14? %r14 is nk. We can use %r15? %r15 is nl.
    # We have no free register for k in scalar loop. We can use the stack for k counter, or spill stride_B to stack and use %rsi for k.
    # Since scalar remainder is small (max 3 iterations), we can just load stride_B from stack each time.
    # Let's do: use %rsi for k, and load stride_B from 8(%rsp) when computing B address.
    # But we need to compute B address: B_base + k*stride_B + j_rem*8.
    # We can do: leaq (%r10,%rsi,8), %rdi? No, stride_B not 8.
    # We'll compute with imul? Too slow. Better to maintain B_row_ptr in a register for scalar loop too.
    # We can use %rbp for B_row_ptr again. But we need to reset it for each j_rem.
    # For each j_rem, we can set B_row_ptr = B_base + j_rem*8, then loop k adding stride_B.
    # Let's do that.

    # We'll restructure scalar loop: for each j_rem, set B_row_ptr = B_base + j_rem*8, then k loop.
    # We have %rbp free (used as B_row_ptr in vector loop). We'll use it here too.
    # But we are already in the scalar loop with %rdx = j_rem. We'll need to recompute B_row_ptr each j_rem.
    # Let's jump to a separate scalar loop label.

    # Actually, let's rewrite the scalar remainder more cleanly after the vector loop.
    # We'll break out and handle scalar separately.

    # For now, let's assume we have a register for k. We'll use %rdi for k (since nj_vec limit is done). But we used %rdi for nj_vec. We can reuse %rdi.
    # Let's restructure the whole Phase 1 with clear register allocation.

    # Given the complexity, I'll rewrite the entire function with careful register allocation in the final code.
    # The above is getting messy. Let's start over with a clean register map.

    # Due to the length, I'll provide a complete, clean implementation in the final answer.
    # The plan was detailed, but the actual assembly needs precise register management.
    # I'll write the complete code now with a consistent register allocation.

    # Let's abort this attempt and write the final code from scratch in the next block.

    # (The assistant will now produce the final, correct assembly code.)

