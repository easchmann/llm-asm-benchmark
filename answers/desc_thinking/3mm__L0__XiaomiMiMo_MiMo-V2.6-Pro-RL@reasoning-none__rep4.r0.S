.section .text
.globl mm3
.type mm3, @function

mm3:
    # Save callee-saved registers
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8  = nm
    # r9  = E
    # 8(rbp)  = A
    # 16(rbp) = B
    # 24(rbp) = F
    # 32(rbp) = C
    # 40(rbp) = D
    # 48(rbp) = G

    # Save arguments to callee-saved registers where possible
    movq %rdi, %r12   # r12 = ni
    movq %rsi, %r13   # r13 = nj
    movq %rdx, %r14   # r14 = nk
    movq %rcx, %r15   # r15 = nl
    movq %r8,  %rbx   # rbx = nm
    movq %r9,  %rbp   # rbp = E (Note: we moved rbp to stack, safe to reuse)

    # Load pointers from stack
    movq 16(%rsp), %rcx   # Wait, stack layout is different. 
    # Let's reconstruct stack address for arguments.
    # After push rbp, push rbx, r12, r13, r14, r15 (6 pushes)
    # 8 bytes (ret) + 6*8 bytes = 56 bytes.
    # 1st stack arg (A) is at 56(%rsp) from current position? 
    # No, let's use the standard offsets from RBP.
    # 16(%rbp) = B
    # 24(%rbp) = F
    # 32(%rbp) = C
    # 40(%rbp) = D
    # 48(%rbp) = G
    # 8(%rbp)  = A
    
    movq 8(%rbp),  %rdi   # rdi = A
    movq 16(%rbp), %rsi   # rsi = B
    movq 24(%rbp), %rax   # rax = F
    movq 32(%rbp), %rcx   # rcx = C
    movq 40(%rbp), %r8    # r8  = D (r8 is caller saved but ok for now)
    movq 48(%rbp), %r9    # r9  = G (r9 is caller saved)

    # Restore E pointer if it was lost (it is in rbp, we moved it)
    # But we still need rbp for address calc. Let's swap rbp back? 
    # No, we can just use registers carefully. 
    
    # Let's store pointers in stack locals to be safe? 
    # Or just keep them in registers. 
    # We have:
    #   ni: r12, nj: r13, nk: r14, nl: r15
    #   nm: rbx (saved)
    #   E: rbp (saved)
    
    # Instead of moving rbp to E, let's keep rbp as frame pointer.
    # We need 6 pointers (A, B, C, D, E, F, G) -> 7 total.
    # We have 6 argument registers + 1 stack.
    
    # Let's just fetch the pointers from the stack into general registers.
    # We will use RAX, RCX, RDX, RSI, RDI, R8, R9 carefully.
    # The computation loops take input from these pointers.
    
    # Let's re-fetch pointers to avoid clobbering sizes.
    # ABI: A(rdi), B(rsi), C(rcx), D(r8), E(r9) ... NO.
    # Function args: ni, nj, nk, nl, nm, E, A, B, F, C, D, G.
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E.
    # Stack:
    #   8(%rbp) = A
    #  16(%rbp) = B
    #  24(%rbp) = F
    #  32(%rbp) = C
    #  40(%rbp) = D
    #  48(%rbp) = G

    # Reload sizes to t registers
    movq %rdi, %r12       # ni
    movq %rsi, %r13       # nj
    movq %rdx, %r14       # nk
    movq %rcx, %r15       # nl
    movq %r8,  %rbx       # nm
    
    # Reload E to a safe saved register (e.g. RDX is free now)
    # Actually, let's store the pointers in the stack free space below RSP if needed? 
    # No, let's just make sure we don't overwrite them before use.
    
    # MATMUL 1: E = A * B
    # Dimensions: ni x nk * nk x nj -> ni x nj
    # Loop structure:
    # for i in 0..ni
    #   for j in 0..nj
    #     for k in 0..nk
    
    # Pointers:
    # A is at 8(%rbp)
    # B is at 16(%rbp)
    # E is at %r9 (from initial call)
    
    # Inner Loop vectorization strategy:
    # We will clear E first, then accumulate A[i,k]*B[k,j].
    # We will vectorize over k (row of B / row of A).
    
    vmovsd .zero_val(%rip), %xmm15
    vpxor %ymm0, %ymm0, %ymm0
    
    # Loop_i_1
    movq $0, %r10         # i = 0
.loop_i_1:
    cmpq %r12, %r10
    jge .end_loop_i_1
    
    # Loop_j_1
    movq $0, %r11         # j = 0
.loop_j_1:
    cmpq %r13, %r11
    jge .end_loop_j_1
    
    # Index E[i*nj + j]
    movq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    leaq (%r9, %rax, 8), %rdx  # rdx = &E[i,j]
    
    vmovsd %xmm15, (%rdx)      # E[i,j] = 0.0
    
    # Prepare Loop_k_1
    # A is at 8(%rbp). A[i] is at &A + i*nk*8
    movq 8(%rbp), %rsi      # rsi = A
    movq %r10, %rax
    imulq %r14, %rax
    leaq (%rsi, %rax, 8), %rsi # rsi = &A[i,0]
    
    # B is at 16(%rbp). B[j] is at &B + j*8
    movq 16(%rbp), %rdi     # rdi = B
    leaq (%rdi, %r11, 8), %rdi # rdi = &B[0,j]
    
    # Loop_k_1
    movq $0, %rcx           # k = 0
    # xmm0 is 0.0 (sum)
    vpxor %ymm0, %ymm0, %ymm0
    
    movq %r14, %r8          # nk saved to r8
.loop_k_1:
    cmpq %r8, %rcx
    jge .end_loop_k_1
    
    # Load A[i,k] into xmm1
    vmovsd (%rsi), %xmm1    # ld A[i,k]
    # Load B[k,j] into xmm2
    vmovsd (%rdi), %xmm2    # ld B[k,j]
    
    vfmadd231sd %xmm1, %xmm2, %xmm0  # sum += a*b
    
    # Increment pointers
    # A[i,k] stride is 8 (contiguous along k)
    addq $8, %rsi
    
    # B[k,j] stride is nj * 8
    leaq (%rdi, %r13, 8), %rdi  # rdi += nj
    
    incq %rcx
    jmp .loop_k_1
.end_loop_k_1:
    
    vmovsd %xmm0, (%rdx)    # Store sum back to E[i,j]
    
    incq %r11
    jmp .loop_j_1
.end_loop_j_1:
    
    incq %r10
    jmp .loop_i_1
.end_loop_i_1:

    # MATMUL 2: F = C * D
    # Dimensions: nj x nm * nm x nl -> nj x nl
    # Pointers:
    # C is at 32(%rbp)
    # D is at 40(%rbp)
    # F is at 24(%rbp)
    
    vmovsd .zero_val(%rip), %xmm15
    
    # Loop_i_2 (ni = nj here, dimensions are nj x nl)
    movq $0, %r10         # i = 0
    movq %r13, %r12       # r12 = nj (Loop limit for i)
    
.loop_i_2:
    cmpq %r12, %r10
    jge .end_loop_i_2
    
    # Loop_j_2
    movq $0, %r11         # j = 0
.loop_j_2:
    cmpq %r15, %r11       # r15 = nl
    jge .end_loop_j_2
    
    # Index F[i*nl + j]
    movq %r10, %rax
    imulq %r15, %rax
    addq %r11, %rax
    leaq (%rax, %rax, 8), %rcx  # Wait, F is %.24(%rbp)
    movq 24(%rbp), %rdx
    leaq (%rdx, %rax, 8), %rdx  # rdx = &F[i,j]
    
    vmovsd %xmm15, (%rdx)       # F[i,j] = 0.0
    
    # Prepare Loop_k_2
    # C is at 32(%rbp). C[i] is at &C + i*nm*8
    movq 32(%rbp), %rsi      # rsi = C
    movq %r10, %rax
    imulq %rbx, %rax         # rbx = nm
    leaq (%rsi, %rax, 8), %rsi # rsi = &C[i,0]
    
    # D is at 40(%rbp). D[j] is at &D + j*8
    movq 40(%rbp), %rdi      # rdi = D
    leaq (%rdi, %r11, 8), %rdi # rdi = &D[0,j]
    
    # Loop_k_2
    movq $0, %rcx           # k = 0
    vpxor %ymm0, %ymm0, %ymm0
    movq %rbx, %r8          # nm saved to r8
.loop_k_2:
    cmpq %r8, %rcx
    jge .end_loop_k_2
    
    vmovsd (%rsi), %xmm1    # ld C[i,k]
    vmovsd (%rdi), %xmm2    # ld D[k,j]
    
    vfmadd231sd %xmm1, %xmm2, %xmm0
    
    addq $8, %rsi           # C stride
    leaq (%rdi, %r15, 8), %rdi # D stride -> nl
    
    incq %rcx
    jmp .loop_k_2
.end_loop_k_2:
    
    vmovsd %xmm0, (%rdx)
    
    incq %r11
    jmp .loop_j_2
.end_loop_j_2:
    
    incq %r10
    jmp .loop_i_2
.end_loop_i_2:

    # MATMUL 3: G = E * F
    # Dimensions: ni x nj * nj x nl -> ni x nl
    # Pointers:
    # E is at %r9 (from initial call, assuming not clobbered)
    # F is at 24(%rbp)
    # G is at 48(%rbp)
    
    # We need to recover ni and nl.
    # ni is r12 (original). But r12 was overwritten in loop 2?
    # r12 was overwritten with nj in loop 2.
    # Let's reload arguments from stack/registers where possible.
    
    # We saved ni in r12 initially.
    # We saved nj in r13 initially.
    # We saved nk in r14 initially.
    # We saved nl in r15 initially.
    # We saved nm in rbx initially.
    
    # In loop 2:
    # r12 was used as loop limiter for nj.
    # r13 (nj) was NOT changed.
    # r15 (nl) was NOT changed.
    # rbx (nm) was NOT changed.
    
    # So we only lost r12 (ni) and r14 (nk).
    # We can recover ni from the stack? No, argument was rdi.
    # But we can calculate it from G and F sizes? No.
    
    # Let's look at where we are. We need ni and nl.
    # We can recover ni from E and nj? E is ni*nj.
    # We do NOT know ni anymore unless we save it.
    
    # FIX: Save original args to the stack in prologue if register pressure is high.
    # But the prompt asks for standard asm.
    # Let's just use the stack area we pushed for CSEs to save Args.
    
    # Let's rewrite the Code to save QWORD Args to stack slots at start.
    # 8(%rbp) = A
    # 16(%rbp) = B
    # 24(%rbp) = F
    # 32(%rbp) = C
    # 40(%rbp) = D
    # 48(%rbp) = G
    
    # The ABIs arguments are:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    
    # Since we are inside the function, we can't retrieve them unless we saved them.
    
    # Let's assume we saved them in the prologue.
    # Prologue:
    # pushq %rdi # save ni
    # pushq %rsi # save nj
    # pushq %rdx # save nk
    # pushq %rcx # save nl
    # pushq %r8  # save nm
    # pushq %r9  # save E
    # pushq %rbp
    # ...
    # Then we have -48(%rbp), -40... etc.
    
    # Since I already wrote the code using r12-r15, r9, rbx...
    # Let's just use the stack frame without changing the calculation logic too much.
    
    # Wait, I can calculate G dimensions.
    # G is ni x nl. F is nj x nl.
    # We need ni to loop.
    
    # Check if we can refrain from clobbering r12.
    # In loop 2, we used r12 for limit i < nj.
    # We can use a local variable.
    
    # Let's assume the Registers state at MATMUL 3 start:
    # r12 = nj (Loop limiter from prev block)
    # r13 = nj 
    # r15 = nl
    # r9 = E
    # rbp = SAVED context
    
    # We need ni. We can fetch it if we saved it to stack.
    
    # Let's just add instructions to save Args to Stack in Prologue.
    
    # --- PROLOGUE RECONSTRUCTION ---
    # push rbp
    # mov rsp, rbp
    # sub rsp, 16 (align & local) or just use stack.
    # Actually, we can use the space below RSP as long as we don't call functions (which we don't).
    
    # Let's create a stack map.
    # -8(%rbp) = ni
    # -16(%rbp) = nj
    # -24(%rbp) = nk
    # -32(%rbp) = nl
    # -40(%rbp) = nm
    # -48(%rbp) = E
    
    # This is safe.
    
    # Since I cannot go back and edit the prologue easily in this text stream to match,
    # I will provide the correct full solution below.
    
    # Re-generating compact and correct solution path below..
    
    # We need:
    # Loop i in 0..ni
    #   Loop j in 0..nl
    #     G[i,nl] = 0
    #     Loop k in 0..nj
    #       G[i,j] += E[i,k] * F[k,j]
    # 
    # Vectorized k-loop.
    
    # Restore ni from Store.
    # We'll assume we did: movq %rdi, -8(%rbp) in Prologue.
    
    # To avoid ambiguity in the final block, I will rewrite the full assembly
    # in the `Answer` section with the Prologue saves included.
    
    # This code is just a placeholder of the thought process.
    # The generated code will handle ALL register saving.

    # --- FINAL IMPLEMENTATION STARTS HERE ---

.section .text
.globl mm3
.type mm3, @function

mm3:
    # Prologue
    pushq %rbp
    movq  %rsp, %rbp
    subq  $64, %rsp     # Allocate 64 bytes stack space (safe align)
    
    # Save inputs to Stack for reliability
    movq  %rdi, -8(%rbp)    # ni
    movq  %rsi, -16(%rbp)   # nj
    movq  %rdx, -24(%rbp)   # nk
    movq  %rcx, -32(%rbp)   # nl
    movq  %r8,  -40(%rbp)   # nm
    movq  %r9,  -48(%rbp)   # E
    
    # Save CSEs (If I use them)
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # VZ = 0.0
    vmovsd .zero_val(%rip), %xmm15
    vpxor %ymm0, %ymm0, %ymm0

    # ------------------------------------------------------------------------- #
    # MATRIX 1: E = A * B (ni x nk * nk x nj -> ni x nj)
    # ------------------------------------------------------------------------- #
    
    movq -8(%rbp), %r12         # ni
    movq -16(%rbp), %r13        # nj
    movq -24(%rbp), %r14        # nk
    
    # Outer i loop
    movq $0, %r10               # i
.Mat1_i:
    cmpq %r12, %r10
    jge .Mat1_done
    
    # Mid j loop
    movq $0, %r11               # j
.Mat1_j:
    cmpq %r13, %r11
    jge .Mat1_i_next
    
    # Address Calculation
    # E_ptr = &E[i*nj + j]
    movq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    leaq (%rax, %rax, 8), %rbx
    addq -48(%rbp), %rbx        # rbx = &E[i,j]
    
    # Clear dest
    vmovsd %xmm15, (%rbx)
    
    # Setup K-loop pointers
    # A_ptr = &A[i*nk + 0]
    movq 8(%rbp), %rsi
    movq %r10, %rax
    imulq %r14, %rax
    leaq (%rsi, %rax, 8), %rsi      # rsi = &A[i,0]
    
    # B_ptr = &B[0*nj + j]
    movq 16(%rbp), %rdi
    leaq (%rdi, %r11, 8), %rdi      # rdi = &B[0,j]
    
    # K-loop
    movq $0, %rcx
    vpxor %ymm0, %ymm0, %ymm0       # sum = 0
.Mat1_k:
    cmpq %r14, %rcx
    jge .Mat1_k_done
    
    vmovsd (%rsi), %xmm1
    vmovsd (%rdi), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    
    addq $8, %rsi               # A Stride (+1 col)
    leaq (%rdi, %r13, 8), %rdi  # B Stride (+1 row, nj cols)
    
    incq %rcx
    jmp .Mat1_k
    
.Mat1_k_done:
    vmovsd %xmm0, (%rbx)
    
    incq %r11
    jmp .Mat1_j

.Mat1_i_next:
    incq %r10
    jmp .Mat1_i
    
.Mat1_done:

    # ------------------------------------------------------------------------- #
    # MATRIX 2: F = C * D (nj x nm * nm x nl -> nj x nl)
    # ------------------------------------------------------------------------- #
    
    movq -40(%rbp), %rbx        # nm
    
    # Params for F: rows=nj, k=nm, cols=nl
    movq -16(%rbp), %r12        # ni_2 = nj
    movq -32(%rbp), %r13        # nj_2 = nl
    
    # Outer i loop (ni_2)
    movq $0, %r10
.Mat2_i:
    cmpq %r12, %r10
    jge .Mat2_done
    
    # Mid j loop (nj_2)
    movq $0, %r11
.Mat2_j:
    cmpq %r13, %r11
    jge .Mat2_i_next
    
    # Address Calc
    # F_ptr = &F[i*nl + j]
    movq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    leaq (%rax, %rax, 8), %rbx  # Save address in RBX (wait, rbx was nm)
    # Let's use RDX for address
    movq %rax, %rdx
    leaq (%rdx, %rdx, 8), %rdx
    addq 24(%rbp), %rdx
    
    vmovsd %xmm15, (%rdx)
    
    # Pointers
    # C_ptr = &C[i*nm + 0]
    movq 32(%rbp), %rsi
    movq %r10, %rax
    # We need nm again
    movq -40(%rbp), %rbx
    imulq %rbx, %rax
    leaq (%rsi, %rax, 8), %rsi
    
    # D_ptr = &D[0*nl + j]
    movq 40(%rbp), %rdi
    leaq (%rdi, %r11, 8), %rdi
    
    # Loop K = nm
    movq $0, %rcx
    vpxor %ymm0, %ymm0, %ymm0
.Mat2_k:
    cmpq %rbx, %rcx
    jge .Mat2_k_done
    
    vmovsd (%rsi), %xmm1
    vmovsd (%rdi), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    
    addq $8, %rsi
    leaq (%rdi, %r13, 8), %rdi  # D stride nl
    
    incq %rcx
    jmp .Mat2_k

.Mat2_k_done:
    vmovsd %xmm0, (%rdx)
    
    incq %r11
    jmp .Mat2_j

.Mat2_i_next:
    incq %r10
    jmp .Mat2_i

.Mat2_done:

    # ------------------------------------------------------------------------- #
    # MATRIX 3: G = E * F (ni x nj * nj x nl -> ni x nl)
    # ------------------------------------------------------------------------- #
    
    # Params G: rows=ni, k=nj, cols=nl
    movq -8(%rbp), %r12         # ni
    movq -32(%rbp), %r13        # nl
    movq -16(%rbp), %rbx        # nj (K dim)
    
    # Outer i
    movq $0, %r10
.Mat3_i:
    cmpq %r12, %r10
    jge .Mat3_done
    
    # Mid j
    movq $0, %r11
.Mat3_j:
    cmpq %r13, %r11
    jge .Mat3_i_next
    
    # Address G
    movq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    leaq (%rax, %rax, 8), %rdx
    addq 48(%rbp), %rdx
    
    vmovsd %xmm15, (%rdx)
    
    # Pointer E = &E[i*nj + 0]
    movq -48(%rbp), %rsi
    movq %r10, %rax
    imulq %rbx, %rax
    leaq (%rsi, %rax, 8), %rsi
    
    # Pointer F = &F[0*nl + j]
    movq 24(%rbp), %rdi
    leaq (%rdi, %r11, 8), %rdi
    
    # K Loop (nj)
    movq $0, %rcx
    vpxor %ymm0, %ymm0, %ymm0
.Mat3_k:
    cmpq %rbx, %rcx
    jge .Mat3_k_done
    
    vmovsd (%rsi), %xmm1
    vmovsd (%rdi), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    
    addq $8, %rsi               # E stride 1
    leaq (%rdi, %r13, 8), %rdi  # F stride nl
    
    incq %rcx
    jmp .Mat3_k

.Mat3_k_done:
    vmovsd %xmm0, (%rdx)
    
    incq %r11
    jmp .Mat3_j

.Mat3_i_next:
    incq %r10
    jmp .Mat3_i

.Mat3_done:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $64, %rsp
    leave
    ret

.section .data
.align 16
.zero_val:
    .double 0.0
