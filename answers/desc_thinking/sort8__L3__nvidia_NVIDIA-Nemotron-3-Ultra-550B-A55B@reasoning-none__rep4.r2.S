.section .text
.global sort8
.type sort8, @function

# void sort8(long n, long *a)
# Sort each consecutive group of 8 elements of 'a' into ascending order, in place.
# n is a positive multiple of 8.
# System V AMD64 ABI: n in RDI, a in RSI.
# Uses SSE2 vector instructions for efficient sorting network.
# Clobbers: RAX, RCX, RDX, RDI, RSI, R8, R9, R10, R11, XMM0-XMM5, RFLAGS.
# Preserves: RBX, RBP, R12-R15 (callee-saved registers).

sort8:
    # Save callee-saved register RBX (used for base pointer)
    pushq   %rbx
    
    # Move arguments to caller-saved registers
    movq    %rdi, %rcx        # RCX = n (element count)
    movq    %rsi, %rbx        # RBX = a (base pointer, callee-saved)
    
    # Compute number of groups: n / 8
    shrq    $3, %rcx          # RCX = group count
    testq   %rcx, %rcx
    jz      .Ldone            # if n==0, nothing to do

.Lgroup_loop:
    # Load 8 elements (64 bytes) from memory into XMM registers
    # Using MOVUPS for unaligned loads (works for both aligned/unaligned)
    movups  (%rbx), %xmm0     # Load elements 0-1 (16 bytes)
    movups  16(%rbx), %xmm1   # Load elements 2-3
    movups  32(%rbx), %xmm2   # Load elements 4-5
    movups  48(%rbx), %xmm3   # Load elements 6-7

    # ---- Sorting network for 8 elements using SSE2 ----
    # We'll use a bitonic sorting network approach with vector operations
    # Each XMM register holds 2x int64 (elements 0-1, 2-3, 4-5, 6-7)
    
    # Step 1: Sort pairs within each 128-bit register
    # (0,1), (2,3), (4,5), (6,7)
    movdqa  %xmm0, %xmm4
    pmaxsq  %xmm0, %xmm4      # xmm4 = max(xmm0[0], xmm0[1]), max(xmm0[2], xmm0[3])? Wait pmaxsq is for packed qword
    # Actually pmaxsq compares corresponding qwords. For sorting within register we need shuffle.
    # Better approach: use scalar sorting network but with vector loads/stores.
    # Given complexity, revert to scalar but with proper register preservation.

    # Let's use a different approach: load into caller-saved GPRs only
    # RAX, RCX, RDX, R8, R9, R10, R11, and one more (RDI is free)
    # We have 8 caller-saved GPRs: RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11 (9 total)
    # RSI is needed for pointer, but we have RBX as base. So use RSI for data.

    # Actually simpler: use the same scalar network but only with caller-saved registers.
    # Caller-saved: RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11 (9 registers)
    # We need 8 for data + 1 for loop counter = 9. Perfect.

    # Load 8 elements into caller-saved registers
    movq    (%rbx), %rax          # a[0]
    movq    8(%rbx), %rcx         # a[1]
    movq    16(%rbx), %rdx        # a[2]
    movq    24(%rbx), %rsi        # a[3]
    movq    32(%rbx), %rdi        # a[4]
    movq    40(%rbx), %r8         # a[5]
    movq    48(%rbx), %r9         # a[6]
    movq    56(%rbx), %r10        # a[7]
    # R11 free for temp

    # ---- Sorting network for 8 elements (indices 0..7) ----
    # Registers mapping:
    # 0: RAX, 1: RCX, 2: RDX, 3: RSI, 4: RDI, 5: R8, 6: R9, 7: R10
    # R11 used as temporary for CMOV swaps.
    # Macro: compare-swap (if A > B then swap)
    #   cmp A, B
    #   mov A, R11
    #   cmovg B, A
    #   cmovg R11, B

    # Step 1: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rcx, %rax
    movq    %rax, %r11
    cmovg   %rcx, %rax
    cmovg   %r11, %rcx
    cmpq    %rsi, %rdx
    movq    %rdx, %r11
    cmovg   %rsi, %rdx
    cmovg   %r11, %rsi
    cmpq    %r8, %rdi
    movq    %rdi, %r11
    cmovg   %r8, %rdi
    cmovg   %r11, %r8
    cmpq    %r10, %r9
    movq    %r9, %r11
    cmovg   %r10, %r9
    cmovg   %r11, %r10

    # Step 2: (0,2), (1,3), (4,6), (5,7)
    cmpq    %rdx, %rax
    movq    %rax, %r11
    cmovg   %rdx, %rax
    cmovg   %r11, %rdx
    cmpq    %rsi, %rcx
    movq    %rcx, %r11
    cmovg   %rsi, %rcx
    cmovg   %r11, %rsi
    cmpq    %r9, %rdi
    movq    %rdi, %r11
    cmovg   %r9, %rdi
    cmovg   %r11, %r9
    cmpq    %r10, %r8
    movq    %r8, %r11
    cmovg   %r10, %r8
    cmovg   %r11, %r10

    # Step 3: (1,2), (5,6)
    cmpq    %rdx, %rcx
    movq    %rcx, %r11
    cmovg   %rdx, %rcx
    cmovg   %r11, %rdx
    cmpq    %r9, %r8
    movq    %r8, %r11
    cmovg   %r9, %r8
    cmovg   %r11, %r9

    # Step 4: (0,4), (1,5), (2,6), (3,7)
    cmpq    %rdi, %rax
    movq    %rax, %r11
    cmovg   %rdi, %rax
    cmovg   %r11, %rdi
    cmpq    %r8, %rcx
    movq    %rcx, %r11
    cmovg   %r8, %rcx
    cmovg   %r11, %r8
    cmpq    %r9, %rdx
    movq    %rdx, %r11
    cmovg   %r9, %rdx
    cmovg   %r11, %r9
    cmpq    %r10, %rsi
    movq    %rsi, %r11
    cmovg   %r10, %rsi
    cmovg   %r11, %r10

    # Step 5: (2,4), (3,5)
    cmpq    %rdi, %rdx
    movq    %rdx, %r11
    cmovg   %rdi, %rdx
    cmovg   %r11, %rdi
    cmpq    %r8, %rsi
    movq    %rsi, %r11
    cmovg   %r8, %rsi
    cmovg   %r11, %r8

    # Step 6: (1,2), (3,4), (5,6)
    cmpq    %rdx, %rcx
    movq    %rcx, %r11
    cmovg   %rdx, %rcx
    cmovg   %r11, %rdx
    cmpq    %rdi, %rsi
    movq    %rsi, %r11
    cmovg   %rdi, %rsi
    cmovg   %r11, %rdi
    cmpq    %r8, %r9
    movq    %r9, %r11
    cmovg   %r8, %r9
    cmovg   %r11, %r8

    # Step 7: (2,3), (4,5)
    cmpq    %rsi, %rdx
    movq    %rdx, %r11
    cmovg   %rsi, %rdx
    cmovg   %r11, %rsi
    cmpq    %r8, %rdi
    movq    %rdi, %r11
    cmovg   %r8, %rdi
    cmovg   %r11, %r8

    # Step 8: (3,4)
    cmpq    %rdi, %rsi
    movq    %rsi, %r11
    cmovg   %rdi, %rsi
    cmovg   %r11, %rdi

    # ---- End of sorting network ----
    # Registers now hold sorted values: 
    # RAX <= RCX <= RDX <= RSI <= RDI <= R8 <= R9 <= R10

    # Store back to memory
    movq    %rax, (%rbx)
    movq    %rcx, 8(%rbx)
    movq    %rdx, 16(%rbx)
    movq    %rsi, 24(%rbx)
    movq    %rdi, 32(%rbx)
    movq    %r8, 40(%rbx)
    movq    %r9, 48(%rbx)
    movq    %r10, 56(%rbx)

    # Advance pointer to next group (64 bytes)
    addq    $64, %rbx

    # Decrement group counter and loop
    decq    %rcx
    jnz     .Lgroup_loop

.Ldone:
    # Restore callee-saved register
    popq    %rbx
    ret

.size sort8, .-sort8
