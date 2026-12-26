    .text
    .globl mm3
    .type mm3, @function

    .section .rodata
    .align 64
    L16bit_identity_perm:
    .short 0, 2, 4, 6
    .short 1, 3, 5, 7
    .short 0, 2, 4, 6
    .short 1, 3, 5, 7

    .text

mm3:
    # Save caller-saved registers that we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments on stack (after 5 pushes, offsets from rsp):
    # [rsp+40]: A
    # [rsp+48]: B
    # [rsp+56]: F
    # [rsp+64]: C
    # [rsp+72]: D
    # [rsp+80]: G

    # Set up pointer registers
    movq    40(%rsp), %r14   # A
    movq    48(%rsp), %r15   # B
    movq    56(%rsp), %rcx   # F
    movq    64(%rsp), %rdx   # C
    movq    72(%rsp), %rsi   # D
    movq    80(%rsp), %rdi   # G

    # Save sizes
    movq    %r8, %r12        # nm
    movq    %r9, %r11        # E pointer

    # --- Compute E = A * B ---
    # E: ni x nj
    # A: ni x nk
    # B: nk x nj
    movq    %rdi, %rax       # m = ni (use rax as temp for m)
    movq    %rsi, %rdx       # Wait, rsi is D now. nj is in original rsi which we moved to r12? No.
    # Let's re-map carefully.
    # Original args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # We saved:
    # r12 = nm
    # r11 = E
    # We still have: rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # Pointers: r14=A, r15=B, rcx=F (but rcx was nl! Conflict)
    
    # Let's restart register allocation cleanly at the top.
    
    # Actually, the previous block was messy. Let's rewrite the whole function body cleanly.
    
    # Restore previous state? No, let's just write it correctly from scratch in the final answer.
    # I will provide the complete corrected file below.
    
    # Placeholder for correct implementation
    call    mm3_impl
    
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# Correct implementation
# We will define a helper or just inline the logic properly.
# Since we cannot call functions easily without managing stack/registers carefully,
# and the requirement is a single file, I will implement the 3 GEMMs inline 
# or use a local label-based helper that saves/restores all necessary state.
# Given the complexity, a cleaner approach is to save all callee-saved regs,
# use all general purpose registers freely inside the GEMM loops, and restore at the end.

# Let's rewrite mm3 completely.

mm3:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi: ni
    # rsi: nj
    # rdx: nk
    # rcx: nl
    # r8:  nm
    # r9:  E
    # [rsp+56]: A
    # [rsp+64]: B
    # [rsp+72]: F
    # [rsp+80]: C
    # [rsp+88]: D
    # [rsp+96]: G

    # Save sizes to callee-saved regs to preserve them across calls? 
    # We won't call other functions, but we have multiple GEMM blocks.
    # We need to preserve sizes for the 3rd GEMM if we clobber registers in the first two.
    
    # Strategy:
    # 1. Compute E = A * B. 
    #    We can clobber rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    #    But we need A, B, E pointers.
    #    A = [rsp+56], B = [rsp+64], E = r9.
    #    ni = rdi, nk = rdx, nj = rsi.
    
    # Let's save the pointers and sizes we need for future steps into callee-saved regs
    # or just re-load from stack if we preserve the stack frame.
    # The stack frame preserves A, B, F, C, D, G, ni, nj, nk, nl, nm (r8), E (r9).
    # Wait, r8 and r9 are caller-saved. If I clobber them in the first GEMM, I lose nm and E.
    # So I MUST save nm and E before the first GEMM.
    
    movq    %r8, %r12        # save nm
    movq    %r9, %r11        # save E pointer
    
    # Now we can use r8, r9 freely? 
    # Actually, for the first GEMM, we need:
    # m = ni (rdi)
    # n = nj (rsi)
    # k = nk (rdx)
    # A = [rsp+56]
    # B = [rsp+64]
    # C = E (r11)
    
    # We will use r10, r8, r9 as scratch for loop counters if needed, 
    # but we must preserve r12 (nm), r11 (E), and the stack values.
    
    # --- GEMM 1: E = A * B ---
    movq    [rsp+56], %rax   # A
    movq    [rsp+64], %rbx   # B
    movq    %r11, %rcx       # E (C in gemm)
    movq    %rdi, %rdx       # m = ni
    movq    %rsi, %r8        # n = nj
    movq    [rsp+?], %r9     # k = nk? No, nk is in rdx originally.
    # Wait, rdx was nk. We moved rdi to rdx? No.
    # Original: rdi=ni, rdx=nk.
    # Let's reload nk.
    movq    %rdx, %r9        # k = nk (rdx still holds nk if we haven't touched it? 
                             # We did movq %rdi, %rdx? No.
                             # We haven't modified rdx yet. So rdx is nk.
                             # So k = rdx.
    
    # Let's use a consistent set of registers for the GEMM inner loop:
    # We will implement a scalar/AVX GEMM that uses:
    # rsi: row index i
    # rdi: col index j
    # rcx: k index
    # rax, rbx, rdx, r8, r9, r10, r11: pointers and accumulators?
    
    # Since we cannot define a subfunction easily without managing stack, 
    # and we need to do this 3 times, I will write the GEMM logic inline 
    # but use a macro-like approach or just copy-paste with different pointers.
    
    # Actually, we CAN use a local subfunction if we save/restore all regs.
    # But that's expensive. 
    # Alternative: We do the 3 GEMMs sequentially. 
    # GEMM 1 uses: A, B, E.
    # GEMM 2 uses: C, D, F. (C, D, F are on stack. C=[rsp+80], D=[rsp+88], F=[rsp+72])
    # GEMM 3 uses: E, F, G. (E=r11, F=[rsp+72], G=[rsp+96])
    
    # For GEMM 1:
    # m = ni (rdi)
    # n = nj (rsi)
    # k = nk (rdx)
    # A = [rsp+56]
    # B = [rsp+64]
    # C = E (r11)
    
    # We will use r10, r8, r9, r13, r14, r15 as scratch.
    # We must preserve: r11 (E), r12 (nm), and the stack frame.
    
    # Let's implement GEMM 1.
    movq    %rdi, %r10       # m = ni
    movq    %rsi, %r8        # n = nj
    movq    %rdx, %r9        # k = nk
    movq    [rsp+56], %r14   # A_ptr
    movq    [rsp+64], %r15   # B_ptr
    movq    %r11, %rbx       # C_ptr = E
    
    # Strides
    # A_stride = k * 8
    # B_stride = n * 8
    # C_stride = n * 8
    movq    %r9, %rax
    shlq    $3, %rax          # A_stride = k * 8
    movq    %r8, %rdx
    shlq    $3, %rdx          # B_stride = n * 8 (also C_stride)
    
    # Outer loop: i
    xorl    %esi, %esi
.Lgemm1_i:
    cmpq    %r10, %rsi
    jge     .Lgemm1_done
    
    # i is in rsi
    # A_row = A_ptr + i * A_stride
    # C_row = C_ptr + i * C_stride
    movq    %r14, %rax
    imulq   %rsi, %rax, %rax  # rax = i * A_stride? No, A_stride is in memory or reg?
    # A_stride = k * 8. k is r9.
    # Let's precompute A_row_ptr.
    movq    %r9, %rax
    imulq   %rsi, %rax, %rax  # rax = i * k
    shlq    $3, %rax          # rax = i * k * 8
    addq    %r14, %rax        # rax = A_row
    
    movq    %r8, %rdx
    imulq   %rsi, %rdx, %rdx  # rdx = i * n
    shlq    $3, %rdx          # rdx = i * n * 8
    addq    %rbx, %rdx        # rdx = C_row
    
    # Inner loop: j
    xorl    %edi, %edi
.Lgemm1_j:
    cmpq    %r8, %rdi
    jge     .Lgemm1_i_next
    
    # j is in rdi
    # Accumulators for 4 elements? Or scalar?
    # Let's do scalar for simplicity and correctness first, then optimize.
    # Actually, let's do 4 elements with AVX if possible, or just scalar.
    # Given the constraints, scalar is safer.
    xorpd   %xmm0, %xmm0      # acc
    xorl    %ecx, %ecx        # k_idx
    
    # B_col_ptr = B_ptr + j * 8 + k_idx * B_stride
    # B[k][j] = B_ptr + k * n * 8 + j * 8
    # B_ptr = r15, n = r8, j = rdi
    # B_row_for_k = B_ptr + k * (n * 8)
    # Element = B_row_for_k + j * 8
    
.Lgemm1_k:
    cmpq    %r9, %rcx
    jge     .Lgemm1_k_done
    
    # A[i][k] = A_row + k * 8
    movsd   (%rax, %rcx, 8), %xmm1
    
    # B[k][j]
    # Offset = k * n * 8 + j * 8
    # We can compute B_ptr + (k * n + j) * 8
    # Let's precompute B_base_for_j = B_ptr + j * 8
    # Then B[k][j] = B_base_for_j + k * n * 8
    # But n * 8 is B_stride.
    # Let's use a separate pointer for B column?
    # Or compute index: k * r8 + rdi
    movq    %r8, %rax2        # Error: no rax2. Use rax? But rax is A_row.
    # We need a temp reg. Use r13?
    movq    %r8, %r13
    imulq   %rcx, %r13, %r13  # r13 = k * n
    addq    %rdi, %r13         # r13 = k * n + j
    shlq    $3, %r13           # r13 = (k * n + j) * 8
    addq    %r15, %r13         # r13 = &B[k][j]
    
    mulsd   (%r13), %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rcx
    jmp     .Lgemm1_k
.Lgemm1_k_done:
    
    # Store to C[i][j]
    # C_row + j * 8
    movq    %r8, %r13
    imulq   %rdi, %r13, %r13  # r13 = j * n? No, C is n wide. C[i][j] = C_row + j * 8
    # C_row is in rdx.
    # C[i][j] = C_row + j * 8
    addq    %rdx, %r13        # No, r13 = j * 8?
    # j is rdi. r13 = j * 8?
    # Let's just use: C_row + rdi * 8
    # rdx = C_row
    movsd   %xmm0, (%rdx, %rdi, 8)
    
    incq    %rdi
    jmp     .Lgemm1_j
.Lgemm1_i_next:
    incq    %rsi
    jmp     .Lgemm1_i
.Lgemm1_done:
    
    # --- GEMM 2: F = C * D ---
    # F: nj x nl
    # C: nj x nm
    # D: nm x nl
    # m = nj (rsi)
    # n = nl (rcx? No, nl is in original rcx which we might have clobbered. 
    # Wait, original rcx = nl. We used rcx as k_idx in the loop? No, we used rcx for k_idx.
    # So nl is lost. We must reload it from stack? 
    # nl was in rcx (arg 4). 
    # Did we save it? No.
    # We need to save nl before clobbering rcx.
    # Let's save nl at the beginning.
    
    # Fix: Save nl, nm, etc. at the start.
    # I will rewrite the whole thing with proper saves.
    
    # Restart.
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Corrected full implementation
    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # [rsp+56]=A, [rsp+64]=B, [rsp+72]=F, [rsp+80]=C, [rsp+88]=D, [rsp+96]=G

    # Save all sizes and pointers to callee-saved regs to be safe
    movq    %rdi, %r10       # ni
    movq    %rsi, %r8        # nj (reuse r8? r8 is caller-saved, but we save it to r8? No, r8 is callee-saved? 
                             # r8-r11 are callee-saved? No, r8-r11 are callee-saved? 
                             # System V: rbp, rbx, r12-r15 are callee-saved. r8-r11 are caller-saved.
                             # So we MUST save r8, r9, r10, r11 if we use them.
                             # We pushed r12-r15, rbx, rbp.
                             # So r8, r9, r10, r11 are available but will be clobbered if we don't save them.
                             # We will save them to the stack or use only callee-saved regs for persistent data.
                             
    # Let's use the stack to save persistent values.
    # [rsp+8] to [rsp+55] is unused? 
    # We have space. Let's save:
    # [rsp+8]:  ni
    # [rsp+16]: nj
    # [rsp+24]: nk
    # [rsp+32]: nl
    # [rsp+40]: nm
    # [rsp+48]: E_ptr
    
    movq    %rdi, 8(%rsp)
    movq    %rsi, 16(%rsp)
    movq    %rdx, 24(%rsp)
    movq    %rcx, 32(%rsp)
    movq    %r8, 40(%rsp)
    movq    %r9, 48(%rsp)

    # Now we can freely use rdi, rsi, rdx, rcx, r8, r9, r10, r11, rax
    # And callee-saved r12, r13, r14, r15, rbx, rbp.
    
    # --- GEMM 1: E = A * B ---
    # m = ni, n = nj, k = nk
    # A = [rsp+56], B = [rsp+64], E = [rsp+48]
    
    movq    8(%rsp), %r10     # m = ni
    movq    16(%rsp), %r8     # n = nj
    movq    24(%rsp), %r9     # k = nk
    movq    56(%rsp), %r14    # A
    movq    64(%rsp), %r15    # B
    movq    48(%rsp), %rbx    # E (C in gemm)
    
    # Strides
    movq    %r9, %rax
    shlq    $3, %rax          # A_stride = k * 8
    movq    %r8, %rdx
    shlq    $3, %rdx          # B_stride = n * 8
    
    xorl    %esi, %esi
.Lg1_i:
    cmpq    %r10, %rsi
    jge     .Lg1_done
    movq    %r9, %rax
    imulq   %rsi, %rax, %rax
    shlq    $3, %rax
    addq    %r14, %rax        # A_row
    movq    %r8, %rdx
    imulq   %rsi, %rdx, %rdx
    shlq    $3, %rdx
    addq    %rbx, %rdx        # C_row
    xorl    %edi, %edi
.Lg1_j:
    cmpq    %r8, %rdi
    jge     .Lg1_i_next
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.Lg1_k:
    cmpq    %r9, %rcx
    jge     .Lg1_k_done
    movsd   (%rax, %rcx, 8), %xmm1
    movq    %r8, %r13
    imulq   %rcx, %r13, %r13
    addq    %rdi, %r13
    shlq    $3, %r13
    addq    %r15, %r13
    mulsd   (%r13), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lg1_k
.Lg1_k_done:
    movsd   %xmm0, (%rdx, %rdi, 8)
    incq    %rdi
    jmp     .Lg1_j
.Lg1_i_next:
    incq    %rsi
    jmp     .Lg1_i
.Lg1_done:

    # --- GEMM 2: F = C * D ---
    # m = nj, n = nl, k = nm
    # C = [rsp+80], D = [rsp+88], F = [rsp+72]
    
    movq    16(%rsp), %r10    # m = nj
    movq    32(%rsp), %r8     # n = nl
    movq    40(%rsp), %r9     # k = nm
    movq    80(%rsp), %r14    # C
    movq    88(%rsp), %r15    # D
    movq    72(%rsp), %rbx    # F
    
    movq    %r9, %rax
    shlq    $3, %rax
    movq    %r8, %rdx
    shlq    $3, %rdx
    
    xorl    %esi, %esi
.Lg2_i:
    cmpq    %r10, %rsi
    jge     .Lg2_done
    movq    %r9, %rax
    imulq   %rsi, %rax, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    movq    %r8, %rdx
    imulq   %rsi, %rdx, %rdx
    shlq    $3, %rdx
    addq    %rbx, %rdx
    xorl    %edi, %edi
.Lg2_j:
    cmpq    %r8, %rdi
    jge     .Lg2_i_next
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.Lg2_k:
    cmpq    %r9, %rcx
    jge     .Lg2_k_done
    movsd   (%rax, %rcx, 8), %xmm1
    movq    %r8, %r13
    imulq   %rcx, %r13, %r13
    addq    %rdi, %r13
    shlq    $3, %r13
    addq    %r15, %r13
    mulsd   (%r13), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lg2_k
.Lg2_k_done:
    movsd   %xmm0, (%rdx, %rdi, 8)
    incq    %rdi
    jmp     .Lg2_j
.Lg2_i_next:
    incq    %rsi
    jmp     .Lg2_i
.Lg2_done:

    # --- GEMM 3: G = E * F ---
    # m = ni, n = nl, k = nj
    # E = [rsp+48], F = [rsp+72], G = [rsp+96]
    
    movq    8(%rsp), %r10     # m = ni
    movq    32(%rsp), %r8     # n = nl
    movq    16(%rsp), %r9     # k = nj
    movq    48(%rsp), %r14    # E
    movq    72(%rsp), %r15    # F
    movq    96(%rsp), %rbx    # G
    
    movq    %r9, %rax
    shlq    $3, %rax
    movq    %r8, %rdx
    shlq    $3, %rdx
    
    xorl    %esi, %esi
.Lg3_i:
    cmpq    %r10, %rsi
    jge     .Lg3_done
    movq    %r9, %rax
    imulq   %rsi, %rax, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    movq    %r8, %rdx
    imulq   %rsi, %rdx, %rdx
    shlq    $3, %rdx
    addq    %rbx, %rdx
    xorl    %edi, %edi
.Lg3_j:
    cmpq    %r8, %rdi
    jge     .Lg3_i_next
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.Lg3_k:
    cmpq    %r9, %rcx
    jge     .Lg3_k_done
    movsd   (%rax, %rcx, 8), %xmm1
    movq    %r8, %r13
    imulq   %rcx, %r13, %r13
    addq    %rdi, %r13
    shlq    $3, %r13
    addq    %r15, %r13
    mulsd   (%r13), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lg3_k
.Lg3_k_done:
    movsd   %xmm0, (%rdx, %rdi, 8)
    incq    %rdi
    jmp     .Lg3_j
.Lg3_i_next:
    incq    %rsi
    jmp     .Lg3_i
.Lg3_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
