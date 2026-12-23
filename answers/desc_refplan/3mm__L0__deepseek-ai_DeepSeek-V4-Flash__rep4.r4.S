        .text
        .globl mm3
        .type mm3, @function

mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Stack after pushes (48 bytes pushed):
        # 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G

        # Save all pointer arguments in callee-saved registers
        # We need: E (in r9 on entry) - we'll keep original r9 in stack or use it
        # A, B, C, D, F, G

        # Store all original pointers on stack to avoid clobbering
        pushq   %r9              # save E (now at 0(%rsp))
        movq    64(%rsp), %rax   # A - but stack just changed! Let me redo
        # After pushing E, stack is now 56 bytes below original entry
        # Original A was at 8(%rsp) on entry, now at 8+56=64(%rsp)
        # but we just pushed another 8 bytes, so...
        # Let me just reload them carefully.

        # Reload everything from stack
        movq    72(%rsp), %r12   # A (was at 56+rsp before extra push)
        # Hmm, this is getting messy. Let me restructure.

        # Better approach: save all needed pointers in callee-saved regs
        # and don't push extra. We have rbx, rbp, r12-r15 available (6 regs)
        # We need A, B, C, D, F, G, E = 7 pointers
        # But E stays in r9 throughout and we save it on stack temporarily.

        # Push the original E
        pushq   %r9              # now E at 0(%rsp)
        # Stack: 56 bytes for pushes + 8 = 64 bytes total pushed
        # Original stack pointer was at entry
        # A lat entry: 8(%rsp), B: 16, F: 24, C: 32, D: 40, G: 48
        # Now those are at 72, 80, 88, 96, 104, 112 respectively

        movq    72(%rsp), %r12    # A
        movq    80(%rsp), %r13    # B
        movq    88(%rsp), %r14    # F
        movq    96(%rsp), %rbp    # C
        movq    104(%rsp), %rbx   # D
        movq    112(%rsp), %r15   # G
        movq    0(%rsp), %r9      # E (restore from where we pushed it)

        # Now all pointers are set:
        # r9=E, r12=A, r13=B, r14=F, rbp=C, rbx=D, r15=G

        # ------------------------------------------------------------
        # Product 1: E = A * B  
        #   p=ni(rbp shouldn't be used yet), r=nk(rdx), q=nj(rsi)
        #   We'll use register mapping for product 1:
        #   rdi=ni, rsi=nj, rdx=nk, r9=E, r12=A, r13=B
        # ------------------------------------------------------------
        movq    %rsi, %r10
        andq    $-4, %r10          # r10 = nj & ~3 (vector count)

        xorl    %eax, %eax         # i = 0
.Lp1_i:
        cmpq    %rdi, %rax
        jge     .Lp1_done

        # Zero row of E: E + i*nj
        movq    %rax, %r11
        imulq   %rsi, %r11
        leaq    (%r9,%r11,8), %r11

        xorl    %ecx, %ecx
.Lp1_zero_vec:
        cmpq    %r10, %rcx
        jae     .Lp1_zero_scalar
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp1_zero_vec
.Lp1_zero_scalar:
        cmpq    %rsi, %rcx
        jge     .Lp1_zero_done
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11,%rcx,8)
        incq    %rcx
        jmp     .Lp1_zero_scalar
.Lp1_zero_done:

        # k loop (k from 0 to nk-1)
        xorl    %r8d, %r8d         # k = 0 (reuse r8 since nm is saved in rdi/rdx etc)
        # Actually r8 must stay as nm for later. Save nm on stack
        pushq   %r8               # save nm at 0(%rsp)
        xorl    %r8d, %r8d         # k = 0

.Lp1_k:
        cmpq    %rdx, %r8
        jge     .Lp1_next_row

        # broadcast A[i][k] = A[i*nk + k]
        movq    %rax, %r14_temp   # can't use r14, it's F
        # Use a different temp - just compute step by step
        movq    %rax, %r14         # r14 is F but we need A row pointer
        imulq   %rdx, %r14         # i*nk
        addq    %r8, %r14          # i*nk + k
        vbroadcastsd (%r12,%r14,8), %ymm0

        # B row k: B[k*nj + 0..nj-1]
        movq    %r8, %r14
        imulq   %rsi, %r14         # k*nj
        leaq    (%r13,%r14,8), %r14

        # j loop over columns of B row
        xorl    %ecx, %ecx
.Lp1_j_vec:
        cmpq    %r10, %rcx
        jae     .Lp1_j_scalar
        vmovupd (%r14,%rcx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r11,%rcx,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp1_j_vec
.Lp1_j_scalar:
        cmpq    %rsi, %rcx
        jge     .Lp1_j_done
        vmovsd  (%r14,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r11,%rcx,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rcx,8)
        incq    %rcx
        jmp     .Lp1_j_scalar
.Lp1_j_done:

        incq    %r8
        jmp     .Lp1_k

.Lp1_next_row:
        incq    %rax
        jmp     .Lp1_i
.Lp1_done:
        # restore nm
        popq    %r8

        # ------------------------------------------------------------
        # Product 2: F = C * D
        #   p=nj(rsi), r=nm(r8), q=nl(rcx)
        #   F in r14, C in rbp, D in rbx
        # ------------------------------------------------------------
        movq    %rcx, %r10
        andq    $-4, %r10          # r10 = nl & ~3

        xorl    %eax, %eax         # i = 0
.Lp2_i:
        cmpq    %rsi, %rax
        jge     .Lp2_done

        # Zero row of F: F + i*nl
        movq    %rax, %r11
        imulq   %rcx, %r11
        leaq    (%r14,%r11,8), %r11

        xorl    %edx, %edx
.Lp2_zero_vec:
        cmpq    %r10, %rdx
        jae     .Lp2_zero_scalar
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rdx,8)
        addq    $4, %rdx
        jmp     .Lp2_zero_vec
.Lp2_zero_scalar:
        cmpq    %rcx, %rdx
        jge     .Lp2_zero_done
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11,%rdx,8)
        incq    %rdx
        jmp     .Lp2_zero_scalar
.Lp2_zero_done:

        # k loop
        xorl    %ebx, %ebx         # k = 0
.Lp2_k:
        cmpq    %r8, %rbx
        jge     .Lp2_next_row

        # broadcast C[i][k] = C[i*nm + k]
        movq    %rax, %r12
        imulq   %r8, %r12
        addq    %rbx, %r12
        vbroadcastsd (%rbp,%r12,8), %ymm0

        # D row k: D[k*nl + 0..nl-1]
        movq    %rbx, %r12
        imulq   %rcx, %r12
        leaq    (%rbx,%r12,8), %r12
        # Oops, that's wrong. Should use D pointer (rbx)
        # Let me redo correctly:
        movq    %rbx, %r12_temp   # save k
        movq    %rbx, %rbx        # D base
        # Actually simpler: use r12 for D row
        pushq   %rbx              # save D
        movq    %r12_temp, %rbx   # k temp
        # Hmm this is messy. Let me use a cleaner approach.

        # Actually just use r12 as pointer base:
        # Save D somewhere else
        pushq   %rbx              # save D base (now 0(%rsp))
        # k in rbx
        movq    %rbx, %r12_temp   # r12_temp = k
        imulq   %rcx, %r12_temp   # k*nl
        addq    (0(%rsp)), %r12_temp  # k*nl + D base
        # That's too complex. Use r13 since we saved B earlier but don't need it now
        # r13 holds B, but Product 1 is done so we can use r13 for D row

        # Actually simpler:
        movq    %rbx, %r13        # r13 = k
        imulq   %rcx, %r13        # r13 = k*nl
        addq    %rbx_orig, %r13   # but we already used rbx as D... 
        # This is getting confusing. Let me just do it in a clean way:
        # Use r13 for D row computation

.Dp2_compute:
        # We have: rbx = D base (saved at entry)
        # rbx currently = k (we clobbered it in k-loop)
        # Save D base before k-loop
        # I'll use a different approach: store D in a stack slot

        # This is too error-prone. Let me restructure the whole function
        # to be cleaner by not saving all 7 pointers in regs.
        # Instead, use stack for some pointers and compute pointers as needed.

        # Restart with a clean implementation:
        # I'll allocate stack space for all pointers

        .equ    PTR_A, 0(%rsp)
        .equ    PTR_B, 8(%rsp)
        .equ    PTR_C, 16(%rsp)
        .equ    PTR_D, 24(%rsp)
        .equ    PTR_E, 32(%rsp)
        .equ    PTR_F, 40(%rsp)
        .equ    PTR_G, 48(%rsp)
        # Reserve 56 bytes stack

        # Actually call convention requires 16-byte alignment at call sites
        # but since this is leaf function and we don't call, we're ok.
        # We'll push 6 regs (48 bytes) then we have 8 bytes = 56 total.
        # After entry, rsp is 8 mod 16 (return address pushed)
        # After 6 pushes (48), it's still 8 mod 16, so we need one more push
        # to align to 16 if we're going to do any stack operations.
        # But we don't call anything, so alignment doesn't matter.
        # Let me just allocate 64 bytes for pointers.

        subq    $64, %rsp

        # Store all pointers
        movq    56+64(%rsp), %rax  # A was at 56 before sub = now at 120
        # Actually let me compute correctly:
        # Entry rsp: return addr pushed, so rsp0 = rsp - 8
        # After 6 pushes: rsp1 = rsp0 - 48
        # After sub $64: rsp2 = rsp1 - 64 = rsp0 - 112
        # Original args: at rsp0+8, rsp0+16, ...
        # So now: A at rsp2+112+8 = rsp2+120, etc.

        movq    120(%rsp), %rax
        movq    %rax, PTR_A
        movq    128(%rsp), %rax
        movq    %rax, PTR_B
        movq    136(%rsp), %rax
        movq    %rax, PTR_F
        movq    144(%rsp), %rax
        movq    %rax, PTR_C
        movq    152(%rsp), %rax
        movq    %rax, PTR_D
        movq    %r9, PTR_E
        movq    160(%rsp), %rax
        movq    %rax, PTR_G

        # Now use registers for loop control
        # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm (original)
        # Keep these intact

        # Product 1: E = A * B
        movq    %rsi, %r10
        andq    $-4, %r10          # r10 = nj & ~3

        xorl    %eax, %eax         # i = 0
.p1_i:
        cmpq    %rdi, %rax
        jge     .p1_done

        # E row pointer: E + i*nj
        movq    %rax, %r9
        imulq   %rsi, %r9
        leaq    (PTR_E), %r11
        addq    %r9, %r11          # r11 = row of E

        # Zero row
        xorl    %r9d, %r9d
.p1_zero_vec:
        cmpq    %r10, %r9
        jae     .p1_zero_scalar
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)
        addq    $4, %r9
        jmp     .p1_zero_vec
.p1_zero_scalar:
        cmpq    %rsi, %r9
        jge     .p1_zero_done
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11,%r9,8)
        incq    %r9
        jmp     .p1_zero_scalar
.p1_zero_done:

        # k loop
        xorl    %r9d, %r9d         # k = 0 (can't use r8, that's nm)
        # Use r8? It's nm but we need it later. Save it.
        pushq   %r8               # save nm
        xorl    %r8d, %r8d         # k = 0

.p1_k:
        cmpq    %rdx, %r8
        jge     .p1_next

        # A[i][k]
        movq    %rax, %r12
        imulq   %rdx, %r12
        addq    %r8, %r12
        movq    PTR_A, %r13
        vbroadcastsd (%r13,%r12,8), %ymm0

        # B[k][j]: B + k*nj
        movq    %r8, %r12
        imulq   %rsi, %r12
        movq    PTR_B, %r13
        leaq    (%r13,%r12,8), %r14

        # j loop
        xorl    %r9d, %r9d
.p1_j_vec:
        cmpq    %r10, %r9
        jae     .p1_j_scalar
        vmovupd (%r14,%r9,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r11,%r9,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%r9,8)
        addq    $4, %r9
        jmp     .p1_j_vec
.p1_j_scalar:
        cmpq    %rsi, %r9
        jge     .p1_j_done
        vmovsd  (%r14,%r9,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r11,%r9,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%r9,8)
        incq    %r9
        jmp     .p1_j_scalar
.p1_j_done:

        incq    %r8
        jmp     .p1_k

.p1_next:
        popq    %r8               # restore nm
        incq    %rax
        jmp     .p1_i
.p1_done:

        # Product 2: F = C * D
        # p=nj(rsi), r=nm(r8), q=nl(rcx)
        movq    %rcx, %r10
        andq    $-4, %r10          # r10 = nl & ~3

        xorl    %eax, %eax         # i = 0
.p2_i:
        cmpq    %rsi, %rax
        jge     .p2_done

        # F row pointer: F + i*nl
        movq    %rax, %r9
        imulq   %rcx, %r9
        movq    PTR_F, %r11
        addq    %r9, %r11

        # Zero row
        xorl    %r9d, %r9d
.p2_zero_vec:
        cmpq    %r10, %r9
        jae     .p2_zero_scalar
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)
        addq    $4, %r9
        jmp     .p2_zero_vec
.p2_zero_scalar:
        cmpq    %rcx, %r9
        jge     .p2_zero_done
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11,%r9,8)
        incq    %r9
        jmp     .p2_zero_scalar
.p2_zero_done:

        # k loop
        xorl    %r9d, %r9d         # k = 0
        # r8 holds nm, that's ok as inner bound
.p2_k:
        cmpq    %r8, %r9
        jge     .p2_next

        # C[i][k]: C + i*nm + k
        movq    %rax, %r12
        imulq   %r8, %r12
        addq    %r9, %r12
        movq    PTR_C, %r13
        vbroadcastsd (%r13,%r12,8), %ymm0

        # D[k][j]: D + k*nl
        movq    %r9, %r12
        imulq   %rcx, %r12
        movq    PTR_D, %r13
        leaq    (%r13,%r12,8), %r14

        # j loop
        xorl    %r9d, %r9d
.p2_j_vec:
        cmpq    %r10, %r9
        jae     .p2_j_scalar
        vmovupd (%r14,%r9,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r11,%r9,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%r9,8)
        addq    $4, %r9
        jmp     .p2_j_vec
.p2_j_scalar:
        cmpq    %rcx, %r9
        jge     .p2_j_done
        vmovsd  (%r14,%r9,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r11,%r9,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%r9,8)
        incq    %r9
        jmp     .p2_j_scalar
.p2_j_done:

        incq    %r9
        jmp     .p2_k

.p2_next:
        incq    %rax
        jmp     .p2_i
.p2_done:

        # Product 3: G = E * F
        # p=ni(rdi), r=nj(rsi), q=nl(rcx)
        movq    %rcx, %r10
        andq    $-4, %r10          # r10 = nl & ~3

        xorl    %eax, %eax         # i = 0
.p3_i:
        cmpq    %rdi, %rax
        jge     .p3_done

        # G row pointer
        movq    %rax, %r9
        imulq   %rcx, %r9
        movq    PTR_G, %r11
        addq    %r9, %r11

        # Zero row
        xorl    %r9d, %r9d
.p3_zero_vec:
        cmpq    %r10, %r9
        jae     .p3_zero_scalar
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)
        addq    $4, %r9
        jmp     .p3_zero_vec
.p3_zero_scalar:
        cmpq    %rcx, %r9
        jge     .p3_zero_done
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11,%r9,8)
        incq    %r9
        jmp     .p3_zero_scalar
.p3_zero_done:

        # k loop over nj
        xorl    %r9d, %r9d         # k = 0
.p3_k:
        cmpq    %rsi, %r9
        jge     .p3_next

        # E[i][k]: E + i*nj + k
        movq    %rax, %r12
        imulq   %rsi, %r12
        addq    %r9, %r12
        movq    PTR_E, %r13
        vbroadcastsd (%r13,%r12,8), %ymm0

        # F[k][j]: F + k*nl
        movq    %r9, %r12
        imulq   %rcx, %r12
        movq    PTR_F, %r13
        leaq    (%r13,%r12,8), %r14

        # j loop
        xorl    %r9d, %r9d
.p3_j_vec:
        cmpq    %r10, %r9
        jae     .p3_j_scalar
        vmovupd (%r14,%r9,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r11,%r9,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%r9,8)
        addq    $4, %r9
        jmp     .p3_j_vec
.p3_j_scalar:
        cmpq    %rcx, %r9
        jge     .p3_j_done
        vmovsd  (%r14,%r9,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r11,%r9,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%r9,8)
        incq    %r9
        jmp     .p3_j_scalar
.p3_j_done:

        incq    %r9
        jmp     .p3_k

.p3_next:
        incq    %rax
        jmp     .p3_i
.p3_done:

        vzeroupper
        addq    $64, %rsp       # remove local area
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size mm3, .-mm3
