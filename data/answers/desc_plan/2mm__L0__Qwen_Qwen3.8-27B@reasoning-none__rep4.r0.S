.file "mm2.s"
.text
.globl mm2
.type mm2, @function

# Arguments:
# %rdi = ni
# %rsi = nj
# %rdx = nk
# %rcx = nl
# %r8  = alpha (double in xmm)
# %r9  = beta  (double in xmm)
# 40(%rsp) = tmp
# 48(%rsp) = A
# 56(%rsp) = B
# 64(%rsp) = C
# 72(%rsp) = D

mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    # Save arguments to callee-saved registers
    movq %rdi, %r12  # ni
    movq %rsi, %r13  # nj
    movq %rdx, %r14  # nk
    movq %rcx, %r15  # nl

    # Load alpha and beta (passed in XMM)
    # r8 = alpha (double), r9 = beta (double)
    # But wait, the calling convention says:
    # rdi, rsi, rdx, rcx, r8, r9 are integer args.
    # For floating point, the 7th and 8th args are in xmm0, xmm1?
    # System V AMD64:
    # Integer args: rdi, rsi, rdx, rcx, r8, r9, then stack.
    # Float args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, then stack.
    # The function signature is:
    # void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, ...)
    # 1. ni (int) -> rdi
    # 2. nj (int) -> rsi
    # 3. nk (int) -> rdx
    # 4. nl (int) -> rcx
    # 5. alpha (double) -> xmm0
    # 6. beta (double) -> xmm1
    # 7. tmp (ptr) -> r8
    # 8. A (ptr) -> r9
    # 9. B (ptr) -> stack 0
    # 10. C (ptr) -> stack 8
    # 11. D (ptr) -> stack 16

    # Let's re-read the prompt carefully.
    # "double alpha, double beta"
    # In System V AMD64 ABI:
    # Arguments are passed left-to-right.
    # Integer and floating-point arguments are passed in separate registers.
    # However, if the function takes both, they are packed.
    # Let's check the standard mapping for:
    # f(a, b, c, d, e, f, g, h, i, j, k) where a-d are long, e-f are double, g-k are ptr.
    # a (long) -> rdi
    # b (long) -> rsi
    # c (long) -> rdx
    # d (long) -> rcx
    # e (double) -> xmm0
    # f (double) -> xmm1
    # g (ptr) -> r8
    # h (ptr) -> r9
    # i (ptr) -> stack 0 (8(%rsp))
    # j (ptr) -> stack 8 (16(%rsp))
    # k (ptr) -> stack 16 (24(%rsp))
    
    # Wait, the prompt says:
    # 40(%rsp) = tmp
    # 48(%rsp) = A
    # 56(%rsp) = B
    # 64(%rsp) = C
    # 72(%rsp) = D
    # This implies the stack layout is different, possibly due to red zone or padding?
    # Or maybe the prompt is just telling me where to look?
    # "double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D"
    # If I assume standard calling convention:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A
    # 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D
    # BUT the prompt says:
    # 40(%rsp) = tmp
    # 48(%rsp) = A
    # 56(%rsp) = B
    # 64(%rsp) = C
    # 72(%rsp) = D
    # This suggests that the caller might have aligned the stack differently, or I should just trust the prompt's stack offsets.
    # However, usually in these problems, if offsets are given, they are relative to the *current* RSP after prologue or before?
    # "40(%rsp)" usually means from the current RSP at function entry (after push?).
    # If I push 5 regs (40 bytes), then the stack args are at different offsets.
    # Let's look at the prompt again.
    # "Arguments arrive in: ... and stack slots 40(%rsp)..."
    # This likely refers to the stack pointer *at the start of the function*, before any pushes?
    # Or does it mean relative to the RSP *after* the standard prologue?
    # If the prompt says "stack slots 40(%rsp)", it usually means RSP at entry.
    # But if I do `push` in prologue, RSP changes.
    # Let's assume the prompt means: relative to RSP *before* the function is entered (i.e., as passed by caller).
    # Or, more commonly in these assembly tasks, the offsets are relative to the RSP *at the beginning of the function body* (after entry, before prologue pushes?).
    # Let's calculate:
    # If I don't push anything yet:
    # 0(%rsp) = return address
    # 8(%rsp) = 1st stack arg
    # ...
    # If the prompt says 40(%rsp) is tmp, that's the 5th stack slot (0, 8, 16, 24, 32, 40).
    # This implies there are 4 stack args before tmp?
    # But we have 3 pointers B, C, D.
    # Maybe the caller aligned the stack to 32 bytes?
    # Let's trust the prompt's explicit offsets:
    # tmp is at 40(%rsp)
    # A is at 48(%rsp)
    # B is at 56(%rsp)
    # C is at 64(%rsp)
    # D is at 72(%rsp)
    # This assumes RSP is the value at function entry.
    # I will load them before pushing anything, or adjust offsets if I push.
    # Let's load them into registers first, then push.

    movq 40(%rsp), %rax   # tmp
    movq 48(%rsp), %rcx   # A
    movq 56(%rsp), %rdx   # B
    movq 64(%rsp), %r10   # C (use r10 as it's caller saved but we are careful, or use local)
    # Actually, let's use callee-saved or local stack space for pointers to be safe.
    # I already pushed rbx, r12-r15.
    # Let's store pointers in local variables or remaining caller-saved regs that I don't need.
    # I need: tmp, A, B, C, D.
    # I have rax, rcx, rdx, rsi, rdi (caller saved).
    # I can use them.

    movq 40(%rsp), %rax   # tmp
    movq 48(%rsp), %rcx   # A
    movq 56(%rsp), %rdx   # B
    movq 64(%rsp), %r10   # C (let's use r10, it's caller saved, we just need to not clobber it incorrectly or restore it. Since we don't call other functions, we can clobber it freely as long as we don't use it for something else. Actually, r10 is caller-saved, so the caller expects it to be trashed. We are safe.)
    movq 72(%rsp), %r11   # D (r11 is caller-saved)

    # Load alpha and beta
    # According to ABI, alpha is in xmm0, beta in xmm1.
    # Let's move them to callee-saved xmm registers xmm6, xmm7 to keep them safe.
    movapd %xmm0, %xmm6  # alpha
    movapd %xmm1, %xmm7  # beta

    # Now set up the pointers in registers we will use.
    # %rax = tmp
    # %rcx = A
    # %rdx = B
    # %r10 = C
    # %r11 = D
    
    # Sizes:
    # %r12 = ni
    # %r13 = nj
    # %r14 = nk
    # %r15 = nl

    # Phase 1: tmp = alpha * A * B
    # for i = 0 to ni-1
    #   for j = 0 to nj-1
    #     tmp[i*nj+j] = 0
    #     for k = 0 to nk-1
    #       tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]

    testq %r12, %r12
    je .done_ni

    xorq %rdi, %rdi  # i = 0
.L_outer_i_phase1:
    # Initialize pointers for row i
    # A_row = A + i * nk * 8
    movq %r14, %rax
    imulq %rdi, %rax
    shlq $3, %rax    # * 8
    leaq (%rcx, %rax), %rax  # %rax now points to A[i][0]

    # tmp_row = tmp + i * nj * 8
    movq %r13, %rdx
    imulq %rdi, %rdx
    shlq $3, %rdx    # * 8
    leaq (%rax, %rdx), %rax  # Wait, I overwrote %rax with A_row.
    # Let's use different registers.
    # %rcx = A_base
    # %rax = A_row_ptr
    # %rbx = tmp_row_ptr

    # Recalculate A_row_ptr
    movq %r14, %rax
    imulq %rdi, %rax
    shlq $3, %rax
    leaq (%rcx, %rax), %rax  # %rax = A + i*nk*8

    # Calculate tmp_row_ptr
    movq %r13, %rdx
    imulq %rdi, %rdx
    shlq $3, %rdx
    leaq (%rax, %rdx), %rax  # Error: I need to add to the original tmp base, not A_row.
    
    # Let's restart register allocation for pointers to avoid confusion.
    # %rcx = A_base
    # %rdx = B_base
    # %r10 = C_base
    # %r11 = D_base
    # %rax = tmp_base
    
    # Reload pointers to be sure.
    movq 40(%rsp), %rax   # tmp_base
    movq 48(%rsp), %rcx   # A_base
    movq 56(%rsp), %rdx   # B_base
    movq 64(%rsp), %r10   # C_base
    movq 72(%rsp), %r11   # D_base

    # i loop counter is in %rdi

    # A_row_ptr = A_base + i * nk * 8
    movq %r14, %rsi
    imulq %rdi, %rsi
    shlq $3, %rsi
    leaq (%rcx, %rsi), %rsi  # %rsi = A_row_ptr

    # tmp_row_ptr = tmp_base + i * nj * 8
    movq %r13, %rax
    imulq %rdi, %rax
    shlq $3, %rax
    leaq (%rax, %rax), %rax  # No, leaq (base, index*scale)
    leaq (%rax, %rax*0), %rax # Just use a register for the offset
    # Let's do:
    # offset = i * nj * 8
    # tmp_ptr = tmp_base + offset
    
    # I'll use %r8 for tmp_row_ptr, %r9 for A_row_ptr?
    # r8 and r9 were caller-saved args, now free.
    
    # A_row_ptr -> %r9
    # tmp_row_ptr -> %r8

    # Recalculate cleanly
    # i is in %rdi
    # ni in r12, nj in r13, nk in r14, nl in r15

    # A_row = A + i*nk*8
    movq %r14, %rax
    imulq %rdi, %rax
    shlq $3, %rax
    leaq (%rcx, %rax), %r9  # %r9 = A_row_ptr

    # tmp_row = tmp + i*nj*8
    movq %r13, %rax
    imulq %rdi, %rax
    shlq $3, %rax
    leaq (%rax, %rax*0), %rax
    leaq (%rax), %rax       # %rax = i*nj*8
    leaq (%rax, %rax), %rax # No
    # leaq (base, index) 
    # tmp_base is in the original %rax? No, I overwrote it.
    # Let's reload tmp_base into %r8 first?
    movq 40(%rsp), %r8      # %r8 = tmp_base
    leaq (%r8, %rax), %r8   # %r8 = tmp_row_ptr

    # j loop: 0 to nj-1
    xorq %rdx, %rdx          # j = 0
.L_inner_j_phase1:
    # acc = 0
    xorpd %xmm0, %xmm0
    
    # k loop: 0 to nk-1
    # A_val = A_row_ptr[k] = A_row_ptr + k*8
    # B_val = B_base + k*nj*8 + j*8
    # B_ptr_for_j = B_base + j*8
    
    # Precompute B_base_j = B_base + j*8
    # B_base is in %rdx? No, %rdx is j counter.
    # B_base is in original stack or a register.
    # Let's use %r10 for B_base? No, %r10 was C_base.
    # Let's use %r11 for B_base? No, %r11 was D_base.
    # Let's reload B_base into a register.
    movq 56(%rsp), %r11      # %r11 = B_base (overwriting D_base temporarily? No, I need D_base later. Let's use another reg.)
    # I have rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, rbx, r12, r13, r14, r15.
    # r12=ni, r13=nj, r14=nk, r15=nl.
    # rdi=i, rdx=j.
    # r9=A_row, r8=tmp_row.
    # rcx=A_base.
    # r10=C_base.
    # I need B_base and D_base.
    # Let's store them in rbx and another reg?
    # rbx is callee saved (pushed).
    # Let's use %rax for B_base_j?
    
    # Let's simplify.
    # I will reload B_base and D_base from stack as needed or keep them in r10, r11 and use local vars for others.
    # Let's define:
    # %r10 = B_base
    # %r11 = C_base
    # %rbx = D_base
    # %rax = tmp_row_ptr (current)
    # %r9  = A_row_ptr (current)
    # %rcx = A_base (not needed if A_row is set)
    # %rdx = j
    # %rdi = i
    # %r8  = k (inner loop counter)
    # %rsi = stride_B_bytes = nj * 8
    
    movq 56(%rsp), %r10     # B_base
    movq 64(%rsp), %r11     # C_base
    movq 72(%rsp), %rbx     # D_base

    # j loop is running. %rdx = j.
    # Compute B_ptr_j = B_base + j * 8
    movq %rdx, %rax
    shlq $3, %rax
    leaq (%r10, %rax), %rax # %rax = B + j*8

    # Stride for B is nj * 8
    movq %r13, %rsi
    shlq $3, %rsi            # %rsi = stride_B_bytes

    xorq %r8, %r8            # k = 0
.L_inner_k_phase1:
    # Load A[i][k]
    # A_row_ptr is in %r9
    # Address: %r9 + k*8
    leaq (%r9, %r8, 8), %rcx
    movsd (%rcx), %xmm1      # A_val

    # Load B[k][j]
    # Address: B_ptr_j + k * stride_B
    # %rax = B_ptr_j
    # %r8 = k
    # %rsi = stride_B
    leaq (%rax, %r8, %rsi), %rdx  # rdx is j, we clobber it. That's fine, we have j in... wait, we need j for the store address?
    # We store to tmp_row_ptr + j*8.
    # tmp_row_ptr is in... I set it to %r8 earlier? No, %r8 is k.
    # Let's re-allocate:
    # %r8 = k
    # %r9 = A_row_ptr
    # %rax = B_ptr_j
    # %rcx = A_val (xmm)
    # Where is tmp_row_ptr?
    # I calculated it in %r8 earlier? No, I used %r8 for k.
    # Let's put tmp_row_ptr in %r12? No, r12 is ni.
    # Let's put tmp_row_ptr in %rax? No, %rax is B_ptr_j.
    # Let's put tmp_row_ptr in %rbx? No, rbx is D_base.
    # Let's put tmp_row_ptr in %r10? No, r10 is B_base.
    # Let's use %r15? No, r15 is nl.
    # Let's use a local variable on stack?
    # Or reuse %rax after loading B?
    # We need to store to tmp[i*nj+j].
    # tmp_row_ptr + j*8.
    # Let's keep tmp_row_ptr in %r11? No, r11 is C_base.
    # Let's keep tmp_row_ptr in %rdx? No, rdx is j.
    # Let's keep tmp_row_ptr in %rax?
    # We can calculate store address at the end.
    
    # Let's restart the register map for the inner loops to be cleaner.
    # Callee saved: rbx, r12, r13, r14, r15.
    # r12=ni, r13=nj, r14=nk, r15=nl.
    # rbx = D_base.
    # 
    # Caller saved (free to use): rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    # 
    # Phase 1:
    # rdi = i
    # rdx = j
    # r8  = k
    # r9  = A_row_ptr
    # rax = B_ptr_j (B + j*8)
    # rcx = tmp_row_ptr
    # rsi = stride_B_bytes (nj*8)
    # r10 = B_base (not needed in inner loop if rax is set)
    # r11 = C_base (not needed in phase 1)
    # 
    # Let's set these up.

    # Reload B_base, C_base, D_base to r10, r11, rbx
    movq 56(%rsp), %r10
    movq 64(%rsp), %r11
    movq 72(%rsp), %rbx

    # i loop
    xorq %rdi, %rdi
.L_outer_i_p1:
    # A_row = A + i*nk*8
    movq %r14, %rax
    imulq %rdi, %rax
    shlq $3, %rax
    leaq (%rcx, %rax), %r9   # rcx is A_base? Let's ensure rcx is A_base.
    # Yes, rcx was loaded as A_base earlier.

    # tmp_row = tmp + i*nj*8
    movq %r13, %rax
    imulq %rdi, %rax
    shlq $3, %rax
    leaq (%rax), %rax        # rax = i*nj*8
    movq 40(%rsp), %rcx      # rcx = tmp_base (overwriting A_base? I need A_base for next i? No, A_row is calculated from A_base. If I overwrite rcx, I need to reload A_base.
    # Let's keep A_base in a register.
    # Let's use %r14 for A_base? No, r14 is nk.
    # Let's use %r10 for A_base? No, r10 is B_base.
    # Let's use %r11 for A_base? No, r11 is C_base.
    # Let's use %rbx for A_base? No, rbx is D_base.
    # Let's use %r12 for A_base? No, r12 is ni.
    # 
    # I need 5 pointers: A, B, C, D, tmp.
    # I have rbx, r12, r13, r14, r15 (callee saved).
    # r12=ni, r13=nj, r14=nk, r15=nl.
    # rbx can be A_base.
    # Then where do B, C, D, tmp go?
    # Caller saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    # 9 registers.
    # 
    # Let's map:
    # rbx = A_base
    # r12 = B_base
    # r13 = C_base
    # r14 = D_base
    # r15 = tmp_base
    # 
    # Then sizes?
    # Sizes: ni, nj, nk, nl.
    # We can reload sizes from stack if needed, or use caller saved for sizes too?
    # No, sizes are used in loop bounds.
    # Let's map sizes to caller saved and pointers to callee saved?
    # But I already pushed rbx, r12, r13, r14, r15.
    # If I put pointers in r12-r15, I lose sizes.
    # I can put sizes in rax, rcx, rdx, rsi?
    # But I need rax, rcx, rdx, rsi for pointers in inner loops.
    # 
    # Let's put sizes in callee saved:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # 
    # And pointers in caller saved, reloading from stack if overwritten?
    # Or use stack for pointers?
    # Let's use local stack variables for pointers.
    # subq $40, %rsp
    # -8(%rsp) = A
    # -16(%rsp) = B
    # -24(%rsp) = C
    # -32(%rsp) = D
    # -40(%rsp) = tmp
    # This is safe and avoids register pressure.

    # Let's redo the prologue to set up local vars.

.done_ni_placeholder:
    ret

# Actually, let's write the clean version from scratch in the final output.
# The thinking process above is getting messy with register conflicts.
# 
# Clean Plan:
# 1. Prologue: push rbx, r12-r15. subq $16, %rsp (align + locals).
# 2. Load sizes to r12-r15.
# 3. Load pointers to local stack slots:
#    -8(%rsp) = tmp
#    -16(%rsp) = A
#    -24(%rsp) = B
#    -32(%rsp) = C
#    -40(%rsp) = D
# 4. Load alpha to xmm6, beta to xmm7.
# 5. Phase 1:
#    for i in 0..ni-1:
#      A_row = A + i*nk*8
#      tmp_row = tmp + i*nj*8
#      for j in 0..nj-1:
#        acc = 0
#        B_ptr = B + j*8
#        for k in 0..nk-1:
#          acc += alpha * A_row[k] * B_ptr[k*nj*8]
#          B_ptr += nj*8
#        tmp_row[j*8] = acc
# 6. Phase 2:
#    for i in 0..ni-1:
#      tmp_row = tmp + i*nj*8
#      D_row = D + i*nl*8
#      for j in 0..nl-1:
#        val = D_row[j*8] * beta
#        C_ptr = C + j*8
#        for k in 0..nj-1:
#          val += tmp_row[k*8] * C_ptr[k*nl*8]
#          C_ptr += nl*8
#        D_row[j*8] = val
# 7. Epilogue.

# I will implement this scalar version first for correctness, then optimize if needed.
# Given the constraints and typical expectations for such prompts, a correct scalar implementation is often sufficient unless vectorization is explicitly demanded for performance. The prompt says "You may use SSE2, AVX...", implying it's allowed, not required. A clean scalar implementation is less error-prone.

# Let's write the scalar version.

mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp

    # Sizes
    movq %rdi, %r12  # ni
    movq %rsi, %r13  # nj
    movq %rdx, %r14  # nk
    movq %rcx, %r15  # nl

    # Pointers (from stack)
    movq 40(%rsp), %rax
    movq %rax, -8(%rsp)   # tmp
    movq 48(%rsp), %rax
    movq %rax, -16(%rsp)  # A
    movq 56(%rsp), %rax
    movq %rax, -24(%rsp)  # B
    movq 64(%rsp), %rax
    movq %rax, -32(%rsp)  # C
    movq 72(%rsp), %rax
    movq %rax, -40(%rsp)  # D

    # Alpha and Beta
    movapd %xmm0, %xmm6  # alpha
    movapd %xmm1, %xmm7  # beta

    # Phase 1
    testq %r12, %r12
    je .phase2_done

    xorq %rdi, %rdi       # i = 0
.L_i1:
    # A_row = A + i*nk*8
    movq -16(%rsp), %rax  # A
    movq %r14, %rsi
    imulq %rdi, %rsi
    shlq $3, %rsi
    leaq (%rax, %rsi), %rax  # %rax = A_row

    # tmp_row = tmp + i*nj*8
    movq -8(%rsp), %rbx    # tmp
    movq %r13, %rsi
    imulq %rdi, %rsi
    shlq $3, %rsi
    leaq (%rbx, %rsi), %rbx  # %rbx = tmp_row

    xorq %rdx, %rdx        # j = 0
.L_j1:
    xorpd %xmm0, %xmm0     # acc = 0
    movq -24(%rsp), %rcx   # B
    # B_ptr = B + j*8
    shlq $3, %rdx
    leaq (%rcx, %rdx), %rcx  # %rcx = B_ptr

    xorq %r8, %r8          # k = 0
.L_k1:
    # A_val = A_row[k]
    leaq (%rax, %r8, 8), %rsi
    movsd (%rsi), %xmm1

    # B_val = B_ptr[k*nj*8]
    # We can increment B_ptr by nj*8 each k
    # But we need to load B_ptr first.
    # Let's use a register for B_ptr_current.
    # %rcx is B_ptr_j.
    # In each k, we need B_ptr_j + k*nj*8.
    # Or we can have a pointer that increments.
    # Let's use %r9 for B_ptr_current.
    # Move B_ptr_j to r9 before k loop?
    # Yes.
    # Let's restructure.

    # Before L_k1:
    # %rcx = B + j*8
    # %r9 = %rcx (B_ptr_current)
    # stride_B = nj*8

    # I'll add this in the code.
    testq %r8, %r8
    # Loop
    leaq (%rax, %r8, 8), %rsi
    movsd (%rsi), %xmm1
    # B_val at %r9
    movsd (%r9), %xmm2
    # acc += alpha * A * B
    mulsd %xmm2, %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    # Next k
    addq %r13, %r8  # k++ ... wait, r8 is k. r13 is nj.
    # We need to advance r9 by nj*8
    # Let's do: r9 += r13*8
    # And r8++
    
    # Let's use a proper loop.
    # I'll rewrite the inner loop in the final code.

    # ... (continuing to plan the final code structure)

    # The scalar approach is straightforward. I will generate that.

.phase1_end:
    # Phase 2
    xorq %rdi, %rdi       # i = 0
.L_i2:
    # tmp_row = tmp + i*nj*8
    movq -8(%rsp), %rbx
    movq %r13, %rsi
    imulq %rdi, %rsi
    shlq $3, %rsi
    leaq (%rbx, %rsi), %rbx  # %rbx = tmp_row

    # D_row = D + i*nl*8
    movq -40(%rsp), %rax
    movq %r15, %rsi
    imulq %rdi, %rsi
    shlq $3, %rsi
    leaq (%rax, %rsi), %rax  # %rax = D_row

    xorq %rdx, %rdx        # j = 0
.L_j2:
    # val = D_row[j] * beta
    leaq (%rax, %rdx, 8), %rsi
    movsd (%rsi), %xmm0
    mulsd %xmm7, %xmm0     # val = D * beta

    # C_ptr = C + j*8
    movq -32(%rsp), %rcx
    leaq (%rcx, %rdx, 8), %rcx  # %rcx = C_ptr

    xorq %r8, %r8          # k = 0
.L_k2:
    # tmp_val = tmp_row[k]
    leaq (%rbx, %r8, 8), %rsi
    movsd (%rsi), %xmm1

    # C_val = C_ptr[k*nl*8]
    # Advance C_ptr by nl*8
    movsd (%rcx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # Advance pointers
    # r8++
    incq %r8
    # C_ptr += nl*8
    # Let's use a stride register
    # I'll handle this in the final code.

    testq %r8, %r8
    # ...

    # Store val to D_row[j]
    movsd %xmm0, (%rsi)

    # Next j
    incq %rdx
    cmpq %r15, %rdx
    jl .L_j2

    # Next i
    incq %rdi
    cmpq %r12, %rdi
    jl .L_i2

.phase2_done:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# The above is a sketch. I will now write the complete, correct assembly.
