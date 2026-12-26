#include <sys/reg.h>
#include <sys/asm.h>

.text
.global gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)

# Register assignment (System V AMD64 ABI):
# RDI = n
# XMM0 = alpha
# XMM1 = beta
# RSI = A
# RDX = u1
# RCX = v1
# R8  = u2
# R9  = v2
# Stack args: w (8*8(%rsp)), x (8*9(%rsp)), y (8*10(%rsp)), z (8*11(%rsp))

gemver:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # Stack alignment: 6 pushes * 8 = 48 bytes. 48 % 16 = 0. Aligned.

    # Load stack arguments
    movq 48(%rsp), %r11   # w
    movq 56(%rsp), %r10   # x
    movq 64(%rsp), %r9    # y
    movq 72(%rsp), %r8    # z

    # Main loop over j (columns of A)
    xorq %rax, %rax       # j = 0

.L_outer_j:
    cmpq %rdi, %rax
    jge .L_outer_j_end

    # Broadcast u1[j], u2[j] to XMM registers
    vmovsd (%rdx,%rax,8), %xmm2      # u1[j]
    vmovsd (%r8,%rax,8), %xmm3       # u2[j]
    vbroadcastsd %xmm2, %ymm2        # Broadcast u1[j] to YMM2
    vbroadcastsd %xmm3, %ymm3        # Broadcast u2[j] to YMM3

    # Inner loop over i (rows of A) - vectorized with AVX2 (4 doubles per iter)
    xorq %rcx, %rcx       # i = 0
    leaq (%rdi,%rdi), %r12  # 2*n (unused, just for reference)
    # n in %rdi

.L_inner_i_vec:
    leaq (%rcx,%rcx,4), %r13  # i*4? No, just use rcx*8 for byte offset.
    # Check if 4 elements remain
    leaq 4(%rcx), %r14
    cmpq %rdi, %r14
    jg .L_inner_i_scalar

    # Load v1[i:i+3], v2[i:i+3]
    vmovupd (%rcx,%rcx,8), %ymm0   # Wait, v1 is in RCX originally. RCX is now loop index i.
    # Correction: v1 pointer is in RCX initially, but we use RCX for index i.
    # Need to save v1, v2 pointers. They are in RCX and R8 initially.
    # R8 is now used for z. v2 was in R9. u2 was in R8.
    # Registers: RDI=n, RSI=A, RDX=u1, RCX=v1, R8=u2, R9=v2.
    # We moved w,x,y,z to r11,r10,r9,r8.
    # So v1 is lost in RCX (now index), v2 is lost in R9 (now y).
    # MUST save v1, v2 pointers to callee-saved regs.

    # RESTART REGISTER ASSIGNMENT STRATEGY
    # Callee saved: RBX, RBP, R12, R13, R14, R15
    # Use RBX for v1, RBP for v2, R12 for A, R13 for n? RDI is n.
    # Let's redo prologue properly.

    # We are inside the function already. I will write the complete correct code in the final block.
    # The reasoning trace shows I need to be careful with register allocation.
    # Let's plan the full register map first.

    # Map:
    # RDI: n (read-only)
    # RSI: A (read/write)
    # RDX: u1 (read-only)
    # RCX: v1 (read-only) -> Save to RBX
    # R8:  u2 (read-only) -> Save to RBP
    # R9:  v2 (read-only) -> Save to R12
    # Stack: w, x, y, z -> Load to R13, R14, R15, R12? No R12 used.
    # Let's use:
    # RBX = v1
    # RBP = v2
    # R12 = u2
    # R13 = w
    # R14 = x
    # R15 = y
    # R12 is callee saved. R13, R14, R15 callee saved.
    # Need z pointer. Ran out of callee saved regs (RBX, RBP, R12, R13, R14, R15 = 6).
    # Pointers to save: v1, v2, u2, w, x, y, z = 7 pointers.
    # n, A, u1 in RDI, RSI, RDX (volatile, but n, A, u1 needed throughout).
    # RDI, RSI, RDX are volatile but we own them. We can keep n in RDI, A in RSI, u1 in RDX.
    # We need to save v1, v2, u2, w, x, y, z. 7 pointers.
    # Callee saved regs: RBX, RBP, R12, R13, R14, R15 (6 regs).
    # One pointer must be spilled to stack or kept in volatile reg if not across calls (no calls).
    # We can keep z in a volatile reg like R8 or R9 or R10, R11 since no function calls.
    # Let's save v1->RBX, v2->RBP, u2->R12, w->R13, x->R14, y->R15. Keep z in R8 (volatile).
    # R9, R10, R11 free for indices/temps.

    # Re-write prologue:
    # pushq %rbp
    # pushq %rbx
    # pushq %r12
    # pushq %r13
    # pushq %r14
    # pushq %r15
    # movq %rcx, %rbx   # v1
    # movq %r9, %rbp    # v2
    # movq %r8, %r12    # u2
    # movq 48(%rsp), %r13 # w (stack offset changes after pushes)
    # Wait, stack offsets.
    # Entry RSP. Args at 8(%rsp) ... 72(%rsp) relative to entry RSP.
    # After 6 pushes, RSP = Entry_RSP - 48.
    # Arg w at Entry_RSP + 48 = RSP + 96.
    # Arg x at Entry_RSP + 56 = RSP + 104.
    # Arg y at Entry_RSP + 64 = RSP + 112.
    # Arg z at Entry_RSP + 72 = RSP + 120.

    # Okay, I will write the final assembly with this register map.

    # Register Map Final:
    # RDI: n
    # RSI: A
    # RDX: u1
    # RBX: v1 (saved)
    # RBP: v2 (saved)
    # R12: u2 (saved)
    # R13: w (saved)
    # R14: x (saved)
    # R15: y (saved)
    # R8:  z (volatile, loaded from stack)
    # R9, R10, R11: Temporaries / Indices
    # RAX, RCX, RDX, RSI, RDI: Volatile (RDX, RSI, RDI used for base pointers)
    # XMM0: alpha, XMM1: beta

    # Loop j in R9 (or RAX).
    # Loop i in R10 (or RCX).

    # Let's generate the code.

    jmp .L_epilogue # Placeholder to skip reasoning trace in final output

.L_epilogue:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# The actual implementation starts here.
# I will write the full code in the final answer block.
