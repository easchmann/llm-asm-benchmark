/* x86-64 Linux, System V ABI
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 */

.text
.globl mm3
.type  mm3, @function

mm3:
    # Prologue
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Save stack arguments to local slots
    # 6 pushes = 48 bytes. RBP + 48 is original RSP.
    movq    48(%rbp), %r12     # A
    movq    56(%rbp), %r13     # B
    movq    64(%rbp), %r14     # F
    movq    72(%rbp), %r15     # C
    movq    80(%rbp), %rbx     # D
    movq    88(%rbp), %r10     # G

    # Allocate space for E pointer
    subq    $8, %rsp
    movq    %r9, -8(%rbp)      # E

    # Save dimensions to callee-saved registers where possible
    # We have R12-R15, RBX occupied by pointers.
    # Let's use a different strategy for dims.
    # We can use caller-saved regs for loops and reload dims if needed,
    # but it's safer to keep dims in callee-saved regs or reload from stack?
    # Actually, dims were in RDI, RSI, RDX, RCX, R8.
    # R10 is now G.
    # Let's store dims in local stack variables too? Or just use the register mappings:
    # We can reuse registers.
    # Let's keep:
    # RDI -> ni
    # RSI -> nj
    # RDX -> nk
    # RCX -> nl
    # R8  -> nm
    # We will save these to local stack or just use them and reload if clobbered.
    # Since they are small and we don't modify them, let's just use them as constants.
    # But we might clobber RSI, RDX, etc. in inner loops.
    # Let's save them to stack slots to be safe.
    # Slot layout from RBP:
    # -8: E_ptr
    # -16: ni
    # -24: nj
    # -32: nk
    # -40: nl
    # -48: nm
    
    # We already used subq $8. Let's allocate 40 more bytes (total 48).
    subq    $40, %rsp
    movq    %rdi, -16(%rbp)    # ni
    movq    %rsi, -24(%rbp)    # nj
    movq    %rdx, -32(%rbp)    # nk
    movq    %rcx, -40(%rbp)    # nl
    movq    %r8,  -48(%rbp)    # nm

    # =====================================================================
    # Block 1: E = A * B
    # E is RBP-8, A is R12, B is R13
    # =====================================================================
    movq    -16(%rbp), %r11    # ni
    movq    -24(%rbp), %r14    # nj  -- Wait, R14 is F ptr! Conflict.
    
    # Re-evaluating register allocation.
    # Callee saved: RBX, R12, R13, R14, R15, RBP.
    # We are using R12, R13, R14, R15, RBX for A, B, F, C, D.
    # We need 5 dims.
    # We can use R14 for nj if we move F ptr elsewhere?
    # No, let's just load dims from stack into temporary caller-saved registers
    # when starting each block, and keep loop counters in other caller-saved regs.
    
    # Block 1:
    # Loads:
    # R12 = A
    # R13 = B
    # E   = -8(%rbp)
    # ni  = -16(%rbp)
    # nj  = -24(%rbp)
    # nk  = -32(%rbp)

    movq    -16(%rbp), %r10    # r10 = ni
    movq    -24(%rbp), %r11    # r11 = nj
    movq    -32(%rbp), %r8     # r8  = nk
    movq    -8(%rbp), %r9      # r9  = E_ptr

    xorq    %rsi, %rsi         # i = 0
.L1_outer:
    cmpq    %r10, %rsi
    jge     .L1_end

    # Pointers for row i
    # A_row = A + i * nk * 8
    movq    %rsi, %rax
    imulq   %r8, %rax
    shlq    $3, %rax
    addq    %r12, %rax         # rax = A_row

    # E_row = E + i * nj * 8
    movq    %rsi, %rax
    imulq   %r11, %rax
    shlq    $3, %rax
    addq    %r9, %rax          # rax = E_row
    movq    %rax, %rcx         # rcx = E_row (scratch for inner)

    xorq    %rdx, %rdx         # j = 0
.L1_mid:
    cmpq    %r11, %rdx
    jge     .L1_inner_end

    # B_col = B + j * 8
    movq    %rdx, %rax
    shlq    $3, %rax
    addq    %r13, %rax         # rax = B_col
    
    # Inner loop: k = 0 to nk-1
    # Accumulate in xmm0
    xorpd   %xmm0, %xmm0
    xorq    %rbx, %rbx         # k = 0 -- Wait, RBX is callee-saved!
    
    # We cannot clobber RBX (D ptr).
    # Let's use RDX for k? No, RDX is j.
    # Let's use RAX for k? No, RAX is B_col (updated in loop).
    # Let's use R8? No, R8 is nk.
    # Let's use R10? No, R10 is ni.
    # Let's use R11? No, R11 is nj.
    # Let's use R12? No, R12 is A.
    # Let's use R13? No, R13 is B.
    # Let's use R14? R14 is F ptr. Clobbering it is bad if we don't restore.
    # Let's use R15? R15 is C ptr.
    # Let's use R9? R9 is E.
    # Let's use RDI? RDI is available (ni is in R10).
    
    # So:
    # RDI = k counter
    # RAX = A_ptr (starts at A_row, increments by 8)
    # R14 = B_ptr (starts at B_col, increments by nj*8) -- Clobber R14 (F ptr)?
    #        We need F ptr later. We can reload from RBP+64.
    #        Or use R15 (C ptr) and reload later?
    #        Let's use R14 for B_ptr in this block. We will reload F ptr at start of Block 2.
    
    movq    %rax, %r14         # r14 = B_ptr
    
    # Need stride for B_ptr: nj * 8.
    # We have R11 = nj.
    # Compute stride in a register?
    # We can compute B_ptr_next = B_ptr + R11*8 using LEA.
    # leaq (%r14, %r11, 8), %r14 -- No, this uses R14 as base and R11 as index.
    # This is perfect.
    
    # Loop:
    # load A[rdi? No, RAX is A_ptr]
    # RAX is A_ptr. We need to increment it by 8 each step.
    # We initialized RAX to A_row.
    
.L1_inner_loop:
    cmpq    %r8, %rdi
    jge     .L1_inner_done
    
    movsd   (%rax), %xmm1
    movsd   (%r14), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    addq    $8, %rax           # A_ptr++
    leaq    (%r14, %r11, 8), %r14 # B_ptr += nj*8
    incq    %rdi               # k++
    jmp     .L1_inner_loop

.L1_inner_done:
    movsd   %xmm0, (%rcx)     # Store to E_row[j]
    addq    $8, %rcx           # E_row++
    incq    %rdx               # j++
    jmp     .L1_mid

.L1_inner_end:
    incq    %rsi               # i++
    jmp     .L1_outer

.L1_end:

    # =====================================================================
    # Block 2: F = C * D
    # F is R14? No, R14 was clobbered in Block 1.
    # Original F ptr is at 64(%rbp).
    # C is R15.
    # D is RBX.
    # nj  = -24(%rbp)
    # nl  = -40(%rbp)
    # nm  = -48(%rbp)
    # =====================================================================
    movq    64(%rbp), %r14     # r14 = F_ptr
    movq    -24(%rbp), %r11    # r11 = nj
    movq    -40(%rbp), %r8     # r8  = nl
    movq    -48(%rbp), %r10    # r10 = nm
    
    # R15 = C_ptr
    # RBX = D_ptr

    xorq    %rsi, %rsi         # i = 0
.L2_outer:
    cmpq    %r11, %rsi
    jge     .L2_end

    # C_row = C + i * nm * 8
    movq    %rsi, %rax
    imulq   %r10, %rax
    shlq    $3, %rax
    addq    %r15, %rax         # rax = C_row
    movq    %rax, %rdi         # rdi = C_ptr for inner loop

    # F_row = F + i * nl * 8
    movq    %rsi, %rax
    imulq   %r8, %rax
    shlq    $3, %rax
    addq    %r14, %rax         # rax = F_row
    movq    %rax, %rcx         # rcx = F_row

    xorq    %rdx, %rdx         # j = 0
.L2_mid:
    cmpq    %r8, %rdx
    jge     .L2_inner_end

    # D_col = D + j * 8
    movq    %rdx, %rax
    shlq    $3, %rax
    addq    %rbx, %rax         # rax = D_col
    movq    %rax, %r13         # r13 = D_ptr (clobbers B ptr, but B is done)

    # Inner loop k = 0 to nm-1
    xorpd   %xmm0, %xmm0
    xorq    %r9, %r9           # r9 = k (was E ptr, now free)

.L2_inner_loop:
    cmpq    %r10, %r9
    jge     .L2_inner_done

    movsd   (%rdi), %xmm1
    movsd   (%r13), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %rdi           # C_ptr++
    leaq    (%r13, %r8, 8), %r13 # D_ptr += nl*8
    incq    %r9                # k++
    jmp     .L2_inner_loop

.L2_inner_done:
    movsd   %xmm0, (%rcx)
    addq    $8, %rcx           # F_row++
    incq    %rdx               # j++
    jmp     .L2_mid

.L2_inner_end:
    incq    %rsi               # i++
    jmp     .L2_outer

.L2_end:

    # =====================================================================
    # Block 3: G = E * F
    # G is R10? No, R10 was used for nm.
    # Original G ptr is at R10 from initial load? No, R10 was G initially,
    # but we moved G to R10 in prologue?
    # Let's check prologue:
    # movq 88(%rbp), %r10 # G
    # So R10 holds G.
    # But in Block 1, R10 was ni.
    # In Block 2, R10 was nm.
    # So we must reload G ptr?
    # We saved G to R10 initially. But R10 was clobbered.
    # Let's reload G from 88(%rbp).
    
    # E is -8(%rbp)
    # F is 64(%rbp)
    # G is 88(%rbp)
    # ni = -16(%rbp)
    # nl = -40(%rbp)
    # nj = -24(%rbp)

    movq    -16(%rbp), %r11    # r11 = ni
    movq    -40(%rbp), %r8     # r8  = nl
    movq    -24(%rbp), %r10    # r10 = nj
    movq    -8(%rbp), %r9      # r9  = E_ptr
    movq    64(%rbp), %r13     # r13 = F_ptr
    movq    88(%rbp), %r14     # r14 = G_ptr

    xorq    %rsi, %rsi         # i = 0
.L3_outer:
    cmpq    %r11, %rsi
    jge     .L3_end

    # E_row = E + i * nj * 8
    movq    %rsi, %rax
    imulq   %r10, %rax
    shlq    $3, %rax
    addq    %r9, %rax          # rax = E_row
    movq    %rax, %rdi         # rdi = E_ptr for inner

    # G_row = G + i * nl * 8
    movq    %rsi, %rax
    imulq   %r8, %rax
    shlq    $3, %rax
    addq    %r14, %rax         # rax = G_row
    movq    %rax, %rcx         # rcx = G_row

    xorq    %rdx, %rdx         # j = 0
.L3_mid:
    cmpq    %r8, %rdx
    jge     .L3_inner_end

    # F_col = F + j * 8
    movq    %rdx, %rax
    shlq    $3, %rax
    addq    %r13, %rax         # rax = F_col
    movq    %rax, %r15         # r15 = F_ptr (clobbers C ptr, C is done)

    # Inner loop k = 0 to nj-1
    xorpd   %xmm0, %xmm0
    xorq    %rbx, %rbx         # rbx = k (clobbers D ptr, D is done)

.L3_inner_loop:
    cmpq    %r10, %rbx
    jge     .L3_inner_done

    movsd   (%rdi), %xmm1
    movsd   (%r15), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %rdi           # E_ptr++
    leaq    (%r15, %r8, 8), %r15 # F_ptr += nl*8
    incq    %rbx               # k++
    jmp     .L3_inner_loop

.L3_inner_done:
    movsd   %xmm0, (%rcx)
    addq    $8, %rcx           # G_row++
    incq    %rdx               # j++
    jmp     .L3_mid

.L3_inner_end:
    incq    %rsi               # i++
    jmp     .L3_outer

.L3_end:

    # Epilogue
    leave
    ret

.size mm3, .-mm3
