.text
.globl mm3
.type mm3, @function

mm3:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    movq    %rsp, %rbp
    
    # Now need to access stack arguments at:
    # rbp+8  = return address (pushed by call)
    # rbp+16 = A (after we pushed rbp)
    # but we also pushed 6 registers before rbp, so offsets are different
    
    # Let me start over with proper frame setup
    # Actually, let me use a different approach and not use rbp for stack
    # Instead, use the stack pointer directly
    # At entry, stack looks like:
    # [rsp] = return address
    # [rsp+8] = A
    # [rsp+16] = B
    # [rsp+24] = F
    # [rsp+32] = C
    # [rsp+40] = D
    # [rsp+48] = G
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Now rsp points to last pushed reg
    # Stack args are at:
    # rsp+8+40 = A (8 for return addr + 40 for 5 pushed regs)
    # etc.
    
    # Store original argument registers that we need to preserve
    movq    %rdi, %r14        # ni
    movq    %rsi, %rbx        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r15        # nm
    
    # Load pointers from stack (accounting for pushes)
    # rsp + 8 (return addr) + 40 (5 pushes) = rsp + 48
    # But we pushed 5 registers, so:
    # Original rsp points to return addr
    # After pushing 5 regs, rsp = original_rsp - 40
    # So stack args are at rsp + 40 + 8 + offset
    # Attr: rsp+48 = A, rsp+56 = B, rsp+64 = F, rsp+72 = C, rsp+80 = D, rsp+88 = G
    
    movq    48(%rsp), %r9     # A
    movq    56(%rsp), %r10    # B
    movq    64(%rsp), %rax    # F (temporarily)
    movq    72(%rsp), %r11    # C
    movq    80(%rsp), %rcx    # D
    movq    88(%rsp), %rdx    # G
    
    # Save pointers we'll need later
    movq    %rax, 32(%rsp)    # save F in unused stack space
    movq    %r11, 24(%rsp)    # save C
    movq    %rcx, 16(%rsp)    # save D
    movq    %rdx, 8(%rsp)     # save G
    movq    %r9, 0(%rsp)      # save A
    movq    %r10, 40(%rsp)    # save B
    
    # E is original r9 - but we overwrote it, so we need original value
    # Original r9 = E, but we saved ni,nj,nk,nl,nm into r14,rbx,r12,r13,r15
    # We never saved original r9!
    # Let me fix by restoring from original register
    # Wait - original r9 was passed as 6th arg (E pointer)
    # But we didn't save it before overwriting
    
    # Hmm, this is getting messy. Let me start completely over with a cleaner approach.
    
    # Cleaner version:
    # At function entry:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # [rsp]=ret_addr, [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    
    # Save all needed values first
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Now: rsp points to last pushed. Stack args shifted by 40 bytes:
    # [rsp+48]=ret, [rsp+56]=A, [rsp+64]=B, [rsp+72]=F, [rsp+80]=C, [rsp+88]=D, [rsp+96]=G
    
    movq    %rdi, %r14        # ni
    movq    %rsi, %rbx        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r15        # nm
    movq    %r9,  %rdi        # E (this is safe now, we're done with rdi)
    
    # Save pointers to memory (use stack slots we control)
    subq    $32, %rsp         # reserve 32 bytes for our variables
    # Now rsp+8, rsp+16, rsp+24, rsp+32 are available (but rsp+0..rsp+31)
    # Actually let's use fixed offsets from rsp after subq
    # rsp+0 = temp, rsp+8 = A, rsp+16 = B, rsp+24 = F, rsp+32 = C, rsp+40 = D, rsp+48 = G
    # But we already have stack args at rsp+56,64,72,80,88,96 after the 5 pushes + 32 subq
    
    # Wait this is getting complicated. Let me just use simpler approach with rbp.
    
    # Actually, standard approach: set up frame pointer first
    # The cleanest way:
    
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Now rbp is our base. Frame:
    # rbp = saved rbp
    # rbp+8 = return address
    # rbp+16 = A, rbp+24=B, rbp+32=F, rbp+40=C, rbp+48=D, rbp+56=G
    # After pushes, rsp = rbp-40 (6 pushes: rbp-8, -16, -24, -32, -40)
    
    # Save arguments that are in registers
    movq    %rdi, %r14        # ni
    movq    %rsi, %rbx        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r15        # nm
    # Note: original r9 = E, need to preserve it
    # We'll save E to stack
    subq    $8, %rsp
    movq    %r9, 0(%rsp)      # save E on stack
    
    # Load other pointers
    movq    16(%rbp), %r9     # A
    movq    24(%rbp), %r10    # B
    movq    32(%rbp), %rax    # F
    movq    40(%rbp), %r11    # C
    movq    48(%rbp), %rcx    # D
    movq    56(%rbp), %rdx    # G
    
    # Save pointers for later use
    movq    %r9,  8(%rsp)     # save A
    movq    %r10, 16(%rsp)    # save B
    movq    %rax, 24(%rsp)    # save F
    movq    %r11, 32(%rsp)    # save C
    movq    %rcx, 40(%rsp)    # save D
    movq    %rdx, 48(%rsp)    # save G
    
    # Get E back
    movq    0(%rsp), %rdi     # rdi = E
    
    # -----------------------------------------------------------------
    # Phase 1: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # r14=ni, rbx=nj, r12=nk, rdi=E, A=8(%rsp), B=16(%rsp)
    movq    8(%rsp), %r9      # A
    movq    16(%rsp), %r10    # B
    
    xorl    %eax, %eax        # i = 0
.L1_i_loop:
    cmpq    %r14, %rax
    jge     .L1_i_done
    
    # A_row = A + i*nk*8
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%r9,%rcx,8), %rsi
    
    # E_row = E + i*nj*8
    movq    %rax, %rdx
    imulq   %rbx, %rdx
    leaq    (%rdi,%rdx,8), %r8
    
    xorl    %ecx, %ecx        # j = 0
.L1_j_loop:
    cmpq    %rbx, %rcx
    jge     .L1_j_done
    
    # dot product
    xorl    %edx, %edx        # k = 0
    xorpd   %xmm0, %xmm0      # sum = 0
.L1_k_loop:
    cmpq    %r12, %rdx
    jge     .L1_k_done
    
    # A[i][k]
    movsd   (%rsi,%rdx,8), %xmm1
    # B[k][j] = B + (k*nj + j)*8
    movq    %rdx, %r11
    imulq   %rbx, %r11
    addq    %rcx, %r11
    movsd   (%r10,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rdx
    jmp     .L1_k_loop
.L1_k_done:
    movsd   %xmm0, (%r8,%rcx,8)
    
    incq    %rcx
    jmp     .L1_j_loop
.L1_j_done:
    incq    %rax
    jmp     .L1_i_loop
.L1_i_done:
    
    # -----------------------------------------------------------------
    # Phase 2: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    movq    32(%rsp), %r9     # C
    movq    40(%rsp), %r10    # D
    movq    24(%rsp), %rdi    # F
    
    xorl    %eax, %eax        # i = 0
.L2_i_loop:
    cmpq    %rbx, %rax        # i < nj?
    jge     .L2_i_done
    
    # C_row = C + i*nm*8
    movq    %rax, %rcx
    imulq   %r15, %rcx        # i*nm
    leaq    (%r9,%rcx,8), %rsi
    
    # F_row = F + i*nl*8
    movq    %rax, %rdx
    imulq   %r13, %rdx        # i*nl
    leaq    (%rdi,%rdx,8), %r8
    
    xorl    %ecx, %ecx        # j = 0
.L2_j_loop:
    cmpq    %r13, %rcx        # j < nl?
    jge     .L2_j_done
    
    xorl    %edx, %edx        # k = 0
    xorpd   %xmm0, %xmm0
.L2_k_loop:
    cmpq    %r15, %rdx        # k < nm?
    jge     .L2_k_done
    
    movsd   (%rsi,%rdx,8), %xmm1  # C[i][k]
    # D[k][j] = D + (k*nl + j)*8
    movq    %rdx, %r11
    imulq   %r13, %r11        # k*nl
    addq    %rcx, %r11        # + j
    movsd   (%r10,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rdx
    jmp     .L2_k_loop
.L2_k_done:
    movsd   %xmm0, (%r8,%rcx,8)
    
    incq    %rcx
    jmp     .L2_j_loop
.L2_j_done:
    incq    %rax
    jmp     .L2_i_loop
.L2_i_done:
    
    # -----------------------------------------------------------------
    # Phase 3: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    movq    0(%rsp), %rdi     # E
    movq    24(%rsp), %rsi    # F
    movq    48(%rsp), %rdx    # G
    
    xorl    %eax, %eax        # i = 0
.L3_i_loop:
    cmpq    %r14, %rax        # i < ni?
    jge     .L3_i_done
    
    # E_row = E + i*nj*8
    movq    %rax, %rcx
    imulq   %rbx, %rcx        # i*nj
    leaq    (%rdi,%rcx,8), %r8
    
    # G_row = G + i*nl*8
    movq    %rax, %rcx
    imulq   %r13, %rcx        # i*nl
    leaq    (%rdx,%rcx,8), %r9
    
    xorl    %ecx, %ecx        # j = 0
.L3_j_loop:
    cmpq    %r13, %rcx        # j < nl?
    jge     .L3_j_done
    
    xorl    %r10d, %r10d      # k = 0
    xorpd   %xmm0, %xmm0
.L3_k_loop:
    cmpq    %rbx, %r10        # k < nj?
    jge     .L3_k_done
    
    # E[i][k] = E_row + k*8
    movsd   (%r8,%r10,8), %xmm1
    # F[k][j] = F + (k*nl + j)*8
    movq    %r10, %r11
    imulq   %r13, %r11        # k*nl
    addq    %rcx, %r11        # + j
    movsd   (%rsi,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %r10
    jmp     .L3_k_loop
.L3_k_done:
    movsd   %xmm0, (%r9,%rcx,8)
    
    incq    %rcx
    jmp     .L3_j_loop
.L3_j_done:
    incq    %rax
    jmp     .L3_i_loop
.L3_i_done:
    
    # Epilogue
    addq    $8, %rsp          # remove saved E
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
