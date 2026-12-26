.text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    pushq   %r10
    pushq   %r11

    # Save arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    # After 8 pushes, original [rsp+X] is now at [rsp+X+64]

    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl
    movq    %r8,  %r10      # nm
    movq    %r9,  %rbp      # E

    movq    72(%rsp), %rbx   # A  (original [rsp+8] + 64)
    movq    80(%rsp), %r11   # B  (original [rsp+16] + 64)
    # F is at original [rsp+24] + 64 = 88(%rsp)
    movq    88(%rsp), %r10   # No, r10 has nm. Let me use a different approach.
    
    # Let me just save all to stack slots for clarity and safety.
    subq    $64, %rsp

    # Save sizes and pointers to stack
    movq    %r12, 0(%rsp)   # ni
    movq    %r13, 8(%rsp)   # nj
    movq    %r14, 16(%rsp)  # nk
    movq    %r15, 24(%rsp)  # nl
    movq    %r10, 32(%rsp)  # nm
    movq    %rbp, 40(%rsp)  # E
    movq    %rbx, 48(%rsp)  # A
    movq    %r11, 56(%rsp)  # B

    movq    152(%rsp), 64(%rsp)  # F? Wait, 152 is too high.
    # Let me recalculate. After subq $64, rsp is lower.
    # The original stack args are now at [rsp + 64 + offset]
    # Original [rsp+8] -> [rsp+64+8] = [rsp+72]
    # Original [rsp+16] -> [rsp+80]
    # Original [rsp+24] -> [rsp+88]
    # Original [rsp+32] -> [rsp+96]
    # Original [rsp+40] -> [rsp+104]
    # Original [rsp+48] -> [rsp+112]

    # I already moved A and B to rbx and r11.
    # Let me save the rest directly from the stack to our local frame.
    
    # Actually, I already saved ni, nj, nk, nl, nm, E, A, B.
    # I still need F, C, D, G.
    # F is at [rsp+88]
    # C is at [rsp+96]
    # D is at [rsp+104]
    # G is at [rsp+112]
    
    # But wait, I overwrote r10 with nm, and I need F.
    # Let me just load F, C, D, G into registers now.
    # F: [rsp+88]
    # C: [rsp+96]
    # D: [rsp+104]
    # G: [rsp+112]

    # Let me use a simpler strategy: just load everything into callee-saved registers at the start.
    # But I've already started. Let me just load F, C, D, G into the stack frame I created.

    movq    88(%rsp),  40(%rsp)   # This is wrong, 40(%rsp) is E.
    
    # This is getting messy. Let me restart with a cleaner approach.

.Lepilogue:
    addq    $64, %rsp
    popq    %r11
    popq    %r10
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mm3, .-mm3
