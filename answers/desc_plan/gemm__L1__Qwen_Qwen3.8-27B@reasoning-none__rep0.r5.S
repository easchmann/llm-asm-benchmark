	.text
	.globl gemm
	.type gemm, @function
	.code64

gemm:
    # System V AMD64 calling convention:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = C
    # %r8  = A
    # %r9  = B

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %r9

    # Align stack to 16 bytes (already aligned after pushes, but let's ensure)
    # 9 pushes = 72 bytes = 4.5 * 16. So we need to subtract 16 to make it 80 (5 * 16).
    # Actually, let's check:
    # rsp was 16-aligned before call.
    # call pushed return address (8 bytes), so rsp is 8 mod 16.
    # We pushed 9 registers = 72 bytes. 72 mod 16 = 8.
    # So current rsp is 8 + 8 = 16 mod 16 = 0.
    # So stack is aligned. We don't need extra sub.

    # Assign arguments to stable registers
    # %r10 = ni
    # %r11 = nj
    # %r15 = nk
    # %r12 = C base
    # %r13 = A base
    # %r14 = B base
    movq    %rdi, %r10
    movq    %rsi, %r11
    movq    %rdx, %r15
    movq    %rcx, %r12
    movq    %r8,  %r13
    movq    %r9,  %r14

    # Compute strides in bytes
    # %r9 = nj * 8 (stride_C and stride_B)
    # %r8 = nk * 8 (stride_A)
    movq    %r11, %r9
    shlq    $3, %r9
    movq    %r15, %r8
    shlq    $3, %r8

    # Broadcast alpha and beta
    vbroadcastsd  %xmm0, %ymm0   # %ymm0 = alpha
    vbroadcastsd  %xmm1, %ymm1   # %ymm1 = beta

    # Main loop over i (rows of C and A)
    xorq    %rax, %rax           # i = 0

.L_outer_loop:
    cmpq    %r10, %rax
    jge     .L_done              # if i >= ni, exit

    # Compute pointer to C[i][0]
    movq    %rax, %rcx
    imulq   %r9, %rcx            # rcx = i * stride_C
    leaq    (%r12, %rcx), %rbx   # rbx = &C[i][0]

    # Compute pointer to A[i][0]
    movq    %rax, %rcx
    imulq   %r8, %rcx            # rcx = i * stride_A
    leaq    (%r13, %rcx), %rdx   # rdx = &A[i][0]

    # --- Step 1: Apply beta to C[i][*] ---
    movq    %r11, %rsi           # rsi = nj (remaining elements)
    movq    %rbx, %rcx           # rcx = ptr to C[i][0]

.L_beta_loop:
    cmpq    $8, %rsi
    jl      .L_beta_tail_start

.L_beta_loop_vec:
    vmovupd (%rcx), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)
    addq    $64, %rcx
    subq    $8, %rsi
    cmpq    $8, %rsi
    jge     .L_beta_loop_vec
    jmp     .L_beta_loop_done

.L_beta_tail_start:
    cmpq    $0, %rsi
    je      .L_beta_loop_done

.L_beta_tail_loop:
    vmovsd  (%rcx), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    addq    $8, %rcx
    subq    $1, %rsi
    jnz     .L_beta_tail_loop

.L_beta_loop_done:

    # --- Step 2: K-loop ---
    # We need a register for k. Let's use %r14 for k counter? No, r14 is B base.
    # Let's use %r15 for nk, and use a counter in %r11? No, r11 is nj.
    # Let's use %rax for i, and use %r14 for k? No, r14 is B base.
    # Let's use %r8 for stride_A, %r9 for stride_B.
    # We can use %rcx as k counter? No, rcx is scratch.
    # Let's use %rsi as k counter? No, rsi is scratch.
    # Let's use %rdx as k counter? No, rdx is A row ptr.
    # Let's use %rbx as k counter? No, rbx is C row ptr.
    # Let's use %r10 as k counter? No, r10 is ni.
    # Let's use %r12 as k counter? No, r12 is C base.
    # Let's use %r13 as k counter? No, r13 is A base.
    # Let's use %r14 as k counter? No, r14 is B base.
    # Let's use %r15 as k counter? No, r15 is nk.
    # We are out of registers!
    # Let's re-evaluate. We have:
    # rax, rbx, rcx, rdx, rsi, rdi, rbp, rsp (not used for data)
    # r8, r9, r10, r11, r12, r13, r14, r15
    # We are using:
    # r10: ni
    # r11: nj
    # r15: nk
    # r12: C base
    # r13: A base
    # r14: B base
    # r9: stride_C/B
    # r8: stride_A
    # rbx: C[i] ptr
    # rdx: A[i] ptr
    # rax: i
    # We need k. Let's use %r11 as k? No, r11 is nj.
    # Let's use %r10 as k? No, r10 is ni.
    # Let's use %r8 as k? No, r8 is stride_A.
    # Let's use %r9 as k? No, r9 is stride_B.
    # Let's use %r15 as k? No, r15 is nk.
    # Let's use %r14 as k? No, r14 is B base.
    # Let's use %r13 as k? No, r13 is A base.
    # Let's use %r12 as k? No, r12 is C base.
    # Let's use %rbx as k? No, rbx is C[i] ptr.
    # Let's use %rdx as k? No, rdx is A[i] ptr.
    # Let's use %rax as k? No, rax is i.
    # We must save one of the constants.
    # Let's save nj (%r11) to stack? Or reuse a register.
    # Actually, we can compute B[k] pointer without a k counter if we use a pointer to B row.
    # Let's use %r14 as pointer to current B row.
    # But we need to update it by stride_B each k step.
    # So we can use %r14 as B row pointer, and use a counter in another register.
    # Let's use %r15 as nk, and use %r14 as B row pointer.
    # Then we need a counter. Let's use %rax? No, rax is i.
    # Let's use %rcx as k counter? rcx is scratch.
    # Let's use %rcx as k counter.
    
    movq    %r14, %rcx           # rcx = B base (start of k=0 row)
    xorq    %rsi, %rsi           # rsi = k = 0

.L_k_loop:
    cmpq    %r15, %rsi
    jge     .L_k_loop_done       # if k >= nk, exit

    # Load A[i][k]
    # A[i][k] is at A_base + i * stride_A + k * 8
    # rdx = A[i][0], so A[i][k] is at rdx + k * 8
    movq    %rsi, %rax
    imulq   $8, %rax
    leaq    (%rdx, %rax), %rax   # rax = &A[i][k]
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2  # ymm2 = alpha * A[i][k]

    # Update C[i][*] with ymm2 * B[k][*]
    # B[k][*] is at rcx (which is B base + k * stride_B)
    # C[i][*] is at rbx
    movq    %r11, %rax           # rax = nj (remaining elements)
    leaq    (%rbx), %rcx         # rcx = C[i] ptr
    movq    %r14, %rdx           # rdx = B[k] ptr (wait, rcx was B row ptr? No, rcx was B base. We need to update it.)
    # Let's fix: we need B[k] pointer.
    # Let's use %r14 as B[k] pointer.
    # Initially r14 = B base.
    # In each k step, r14 += stride_B.
    # But we used r14 for B base initially. So we can use it as B[k] pointer.
    # Let's reset:
    # At start of k loop, r14 should be B base + k * stride_B.
    # But we modified r14? No, we just read it.
    # Let's use a separate register for B[k] pointer.
    # Let's use %r8 for B[k] pointer? No, r8 is stride_A.
    # Let's use %r9 for B[k] pointer? No, r9 is stride_B.
    # Let's use %r13 for B[k] pointer? No, r13 is A base.
    # Let's use %r12 for B[k] pointer? No, r12 is C base.
    # Let's use %rbx for B[k] pointer? No, rbx is C[i] ptr.
    # Let's use %rdx for B[k] pointer? No, rdx is A[i] ptr.
    # Let's use %rcx for B[k] pointer? No, rcx is k counter.
    # Let's use %rax for B[k] pointer? No, rax is i.
    # We are stuck again.
    
    # Let's simplify: Use %r14 as B[k] pointer.
    # At start of i loop, set r14 = B base.
    # In k loop, use r14 as B[k] pointer, then increment by stride_B.
    # But we need nk to be in a register. It is in r15.
    # We need k counter. Let's use %rsi as k counter.
    # We need nj. It is in r11.
    # We need C[i] ptr. It is in rbx.
    # We need A[i] ptr. It is in rdx.
    # We need alpha*A[i][k]. It is in ymm2.
    # We need stride_B. It is in r9.
    # We need stride_A. It is in r8.
    # We need C base. It is in r12.
    # We need A base. It is in r13.
    # We need B base. It is in r14 (but we will use it as B[k] ptr).
    # So at start of i loop, set r14 = B base.
    
    # Let's rewrite the k loop setup:
    # We are inside i loop.
    # Set r14 = B base.
    # Set rsi = 0 (k counter).
    
    # But we already have r14 = B base from prologue.
    # So we just need to reset r14 to B base at start of each i loop?
    # No, B base is constant. So r14 can stay as B base.
    # But we want to use it as B[k] pointer.
    # So at start of k loop, set r14 = B base.
    
    # Let's do that:
    movq    %r14, %rcx           # rcx = B base (save it)
    movq    %rcx, %r14           # r14 = B base (start of k=0 row)
    
    # Now rsi = k counter (already 0 from xorq above? No, we didn't xorq rsi yet in this version)
    # Let's xorq rsi now.
    xorq    %rsi, %rsi           # rsi = k = 0

.L_k_loop_actual:
    cmpq    %r15, %rsi
    jge     .L_k_loop_done

    # Load A[i][k]
    movq    %rsi, %rax
    imulq   $8, %rax
    leaq    (%rdx, %rax), %rax   # rax = &A[i][k]
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2  # ymm2 = alpha * A[i][k]

    # Update C[i][*] with ymm2 * B[k][*]
    movq    %r11, %rax           # rax = nj (remaining elements)
    leaq    (%rbx), %rcx         # rcx = C[i] ptr
    movq    %r14, %rdx           # rdx = B[k] ptr

.L_j_loop_vec:
    cmpq    $8, %rax
    jl      .L_j_loop_tail

.L_j_loop_vec_inner:
    vmovupd (%rdx), %ymm3        # load B[k][j..j+7]
    vmulpd  %ymm2, %ymm3, %ymm3  # ymm3 = (alpha*A[i][k]) * B[k][j..j+7]
    vaddpd  (%rcx), %ymm3, %ymm3 # ymm3 += C[i][j..j+7]
    vmovupd %ymm3, (%rcx)        # store to C
    addq    $64, %rcx
    addq    $64, %rdx
    subq    $8, %rax
    cmpq    $8, %rax
    jge     .L_j_loop_vec_inner
    jmp     .L_j_loop_done

.L_j_loop_tail:
    cmpq    $0, %rax
    je      .L_j_loop_done

.L_j_loop_tail_inner:
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rcx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    addq    $8, %rcx
    addq    $8, %rdx
    subq    $1, %rax
    jnz     .L_j_loop_tail_inner

.L_j_loop_done:
    # Increment k
    addq    $1, %rsi
    addq    %r9, %r14            # r14 += stride_B
    jmp     .L_k_loop_actual

.L_k_loop_done:

    # Increment i
    addq    $1, %rax
    jmp     .L_outer_loop

.L_done:
    # Restore registers
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

	.size gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
