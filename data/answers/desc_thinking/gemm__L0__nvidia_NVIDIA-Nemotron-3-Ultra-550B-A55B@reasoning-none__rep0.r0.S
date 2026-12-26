#include <sys/reg.h>
#include <sys/asm.h>

# Macro to get register names for GCC asm compatibility
#ifdef __x86_64__
#define REG_RDI %rdi
#define REG_RSI %rsi
#define REG_RDX %rdx
#define REG_RCX %rcx
#define REG_R8  %r8
#define REG_R9  %r9
#define REG_RAX %rax
#define REG_RBX %rbx
#define REG_RBP %rbp
#define REG_RSP %rsp
#define REG_R10 %r10
#define REG_R11 %r11
#define REG_R12 %r12
#define REG_R13 %r13
#define REG_R14 %r14
#define REG_R15 %r15
#define PUSHQ pushq
#define POPQ popq
#define MOVQ movq
#define ADDQ addq
#define SUBQ subq
#define IMULQ imulq
#define CMPQ cmpq
#define JNE jne
#define JL jl
#define JE je
#define JMP jmp
#define XORQ xorq
#define TESTQ testq
#define SALQ salq
#define SARQ sarq
#define LEAQ leaq
#else
.error "x86-64 only"
#endif

.section .text
.balign 32
.globl gemm
.type gemm, @function

gemm:
    # Prologue: Save callee-saved registers
    PUSHQ REG_RBP
    MOVQ REG_RSP, REG_RBP
    PUSHQ REG_RBX
    PUSHQ REG_R12
    PUSHQ REG_R13
    PUSHQ REG_R14
    PUSHQ REG_R15

    # Argument mapping (System V AMD64 ABI):
    # RDI = ni, RSI = nj, RDX = nk
    # RCX = alpha (double), R8 = beta (double)
    # R9 = C, [RSP+48] = A, [RSP+56] = B (after pushing 5 regs + RBP, RSP offset is 48 for 7th arg, 56 for 8th)
    # Stack layout relative to RBP:
    # [RBP+16] = Return Address
    # [RBP+24] = Old RBP
    # [RBP+32] = RBX, [RBP+40] = R12, [RBP+48] = R13, [RBP+56] = R14, [RBP+64] = R15
    # [RBP+72] = 7th Arg (A), [RBP+80] = 8th Arg (B)

    MOVQ REG_RDI, REG_R12       # R12 = ni
    MOVQ REG_RSI, REG_R13       # R13 = nj
    MOVQ REG_RDX, REG_R14       # R14 = nk
    MOVQ 72(REG_RBP), REG_R15   # R15 = A
    MOVQ 80(REG_RBP), REG_RBX   # RBX = B
    MOVQ REG_R9, REG_R8         # R8 = C (R9 is 6th arg)

    # Load alpha, beta into XMM registers
    MOVQ REG_RCX, REG_RAX
    MOVQ REG_R8, REG_RDX        # R8 holds beta, RCX holds alpha (passed in integer regs)
    # Move alpha (RCX) -> XMM0, beta (R8) -> XMM1
    MOVQ REG_RCX, %xmm0         # This moves bits, need to use movq to xmm
    MOVQ REG_R8, %xmm1
    # Correct way to load double from GPR to XMM:
    MOVQ REG_RCX, -8(REG_RSP)   # Temp store alpha
    MOVQ REG_R8, -16(REG_RSP)   # Temp store beta
    MOVSD -8(REG_RSP), %xmm0    # XMM0 = alpha
    MOVSD -16(REG_RSP), %xmm1   # XMM1 = beta

    # Broadcast alpha, beta to YMM registers for vector ops
    VBROADCASTSD %xmm0, %ymm2   # YMM2 = alpha (4x)
    VBROADCASTSD %xmm1, %ymm3   # YMM3 = beta (4x)

    # Constants
    XORQ REG_RAX, REG_RAX
    MOVQ $4, REG_R10            # R10 = VEC_SIZE (4 doubles per YMM)
    MOVQ $8, REG_R11            # R11 = sizeof(double)

    # Outer loop: for i in 0..ni-1
    XORQ REG_RDI, REG_RDI       # RDI = i = 0
.L_outer_i:
    CMPQ REG_R12, REG_RDI
    JGE .L_outer_i_end

    # --- Scale C row i by beta ---
    # C_row = C + i * nj
    MOVQ REG_RDI, REG_RAX
    IMULQ REG_R13, REG_RAX      # RAX = i * nj
    LEAQ (REG_R8, REG_RAX, 8), REG_RBP  # RBP = &C[i*nj] (reuse RBP as pointer, save old RBP? No, frame pointer not needed after setup)
                                        # Actually, better to use a free reg. R15 is A, RBX is B, R12=ni, R13=nj, R14=nk.
                                        # Free: RAX, RCX, RDX, RSI, RDI (loop counter), R8 (C base), R9, R10, R11.
                                        # Let's use RSI for C_row_ptr.
    MOVQ REG_R8, REG_RSI
    ADDQ REG_RAX, REG_RSI
    SALQ $3, REG_RSI            # RSI = C + i*nj*8 (byte offset)

    # Vectorized scale loop (4 doubles per iter)
    XORQ REG_RAX, REG_RAX       # j = 0
    MOVQ REG_R13, REG_RDX       # RDX = nj
    SHRQ $2, REG_RDX            # RDX = nj / 4
    TESTQ REG_RDX, REG_RDX
    JZ .L_scale_remainder
.L_scale_vec:
    VMOVUPD (REG_RSI, REG_RAX, 8), %ymm4      # Load 4 doubles
    VMULPD %ymm3, %ymm4, %ymm4                # Multiply by beta
    VMOVUPD %ymm4, (REG_RSI, REG_RAX, 8)      # Store
    ADDQ $4, REG_RAX
    DECQ REG_RDX
    JNZ .L_scale_vec
.L_scale_remainder:
    # Handle remainder (nj % 4)
    MOVQ REG_R13, REG_RDX
    ANDQ $3, REG_RDX
    JZ .L_scale_done
.L_scale_scalar:
    MOVSD (REG_RSI, REG_RAX, 8), %xmm4
    MULSD %xmm1, %xmm4
    MOVSD %xmm4, (REG_RSI, REG_RAX, 8)
    INCQ REG_RAX
    DECQ REG_RDX
    JNZ .L_scale_scalar
.L_scale_done:

    # --- Compute C[i, :] += alpha * A[i, k] * B[k, :] for k in 0..nk-1 ---
    # A_row = A + i * nk
    MOVQ REG_RDI, REG_RAX
    IMULQ REG_R14, REG_RAX      # RAX = i * nk
    LEAQ (REG_R15, REG_RAX, 8), REG_R15   # R15 = &A[i*0] (Update R15 to current row start)
    # Note: R15 was base A. Now it points to row i.

    XORQ REG_RDX, REG_RDX       # RDX = k = 0
.L_loop_k:
    CMPQ REG_R14, REG_RDX
    JGE .L_loop_k_end

    # Load A[i, k] (scalar)
    MOVSD (REG_R15, REG_RDX, 8), %xmm4
    VBROADCASTSD %xmm4, %ymm4   # YMM4 = Aik (4x)

    # Multiply by alpha: YMM4 = alpha * Aik
    VMULPD %ymm2, %ymm4, %ymm4

    # B_row = B + k * nj
    MOVQ REG_RDX, REG_RAX
    IMULQ REG_R13, REG_RAX      # RAX = k * nj
    LEAQ (REG_RBX, REG_RAX, 8), REG_RAX   # RAX = &B[k*nj] (byte ptr)

    # Inner loop: j = 0 .. nj-1, step 4
    XORQ REG_RCX, REG_RCX       # RCX = j = 0
    MOVQ REG_R13, REG_RSI       # RSI = nj
    SHRQ $2, REG_RSI            # RSI = nj / 4
    TESTQ REG_RSI, REG_RSI
    JZ .L_inner_k_remainder

    # Prefetch next B cache line? Optional.
.L_inner_k_vec:
    # Load B[k, j:j+4]
    VMOVUPD (REG_RAX, REG_RCX, 8), %ymm5
    # FMA: C = C + YMM4 * YMM5
    # Load C
    VMOVUPD (REG_R8, REG_RDI, 8), %ymm6  # Wait, C pointer is RSI (saved earlier)? No, RSI used for nj/4.
    # C base is in R8. Row offset is in RDI (i*nj*8)? No, RDI is loop counter i.
    # We calculated C_row_ptr in RSI earlier, but overwrote it.
    # Recalculate C_row_ptr or keep it in a register.
    # Registers: R8=C_base, RDI=i, R13=nj.
    # C_ptr = R8 + i*nj*8 + j*8.
    # We have RDI=i. Let's keep C_row_base in a register. R9 is free.
    # Let's save C_row_base in R9 before k-loop.
    # Actually, R9 is free (6th arg was in R9, moved to R8).
    # Let's use R9 for C_row_ptr (byte address).
    # Need to move C_row_ptr calculation before k-loop.

    # --- RESTRUCTURE REGISTER USAGE ---
    # R12=ni, R13=nj, R14=nk
    # R15=A_base, RBX=B_base, R8=C_base
    # RDI=i, RDX=k, RCX=j
    # R9 = C_row_ptr (byte addr)
    # R10 = 4, R11 = 8
    # YMM2=alpha, YMM3=beta
    # YMM4=Aik*alpha, YMM5=B_vec, YMM6=C_vec

    # We need to restart register allocation logic in comments, but code must be linear.
    # I will write the code assuming the register assignment defined *now*.

    # Register Map:
    # R12: ni
    # R13: nj
    # R14: nk
    # R15: A_base (const)
    # RBX: B_base (const)
    # R8:  C_base (const)
    # R9:  C_row_ptr (updated per i)
    # RDI: i (outer loop)
    # RDX: k (middle loop)
    # RCX: j (inner loop) / temp
    # RSI: temp / loop bounds
    # RAX: temp / address calc
    # R10: VEC_SIZE (4)
    # R11: sizeof(double) (8)

    # This requires rewriting the entry sequence. I will output the complete correct code block.

    # (Self-correction: The previous code block was partial reasoning. I will now generate the final optimized assembly.)

    JMP .L_restart_marker # Placeholder to ignore previous partial code in thought trace.

.L_restart_marker:
    # This label doesn't exist in final output. Just generating final code now.

.section .text
.balign 32
.globl gemm
.type gemm, @function
gemm:
    # Save callee-saved: RBX, RBP, R12-R15
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Args:
    # %rdi = ni, %rsi = nj, %rdx = nk
    # %rcx = alpha (bits), %r8 = beta (bits)
    # %r9 = C
    # 7th arg (A) at 16(%rbp) [Saved RBP] + 8*5 (RBX, R12, R13, R14, R15) = 56(%rbp)? 
    # Stack: Ret(8), RBP(8), RBX(8), R12(8), R13(8), R14(8), R15(8) -> 56 bytes offset from RBP.
    # 7th arg at 56(%rbp), 8th arg at 64(%rbp).
    movq %rdi, %r12       # r12 = ni
    movq %rsi, %r13       # r13 = nj
    movq %rdx, %r14       # r14 = nk
    movq 56(%rbp), %r15   # r15 = A
    movq 64(%rbp), %rbx   # rbx = B
    movq %r9, %r8         # r8 = C

    # Load alpha, beta from integer regs to xmm/ymm
    # alpha in %rcx, beta in %r8 (original r8, but we moved C to r8. Beta is in original %r8 register which is now holding C? No.)
    # Calling convention: 1:RDI, 2:RSI, 3:RDX, 4:RCX, 5:R8, 6:R9, 7:Stack, 8:Stack.
    # Arg 4 (alpha) = RCX. Arg 5 (beta) = R8.
    # We did: movq %r9, %r8. This overwrites R8 (beta) with C.
    # We must save beta BEFORE overwriting R8.
    
    # Fix: Save alpha/beta first.
    movq %rcx, -8(%rsp)   # Spill alpha
    movq %r8, -16(%rsp)   # Spill beta
    movq %r9, %r8         # r8 = C (6th arg)
    movq 56(%rbp), %r15   # r15 = A (7th arg)
    movq 64(%rbp), %rbx   # rbx = B (8th arg)
    
    movsd -8(%rsp), %xmm0   # xmm0 = alpha
    movsd -16(%rsp), %xmm1  # xmm1 = beta
    vbroadcastsd %xmm0, %ymm2  # ymm2 = alpha * 4
    vbroadcastsd %xmm1, %ymm3  # ymm3 = beta * 4

    # Constants
    movq $4, %r10         # VEC_SIZE
    movq $8, %r11         # sizeof(double)

    # Outer loop i
    xorq %rdi, %rdi       # rdi = i = 0
.L_loop_i:
    cmpq %r12, %rdi
    jge .L_end_i

    # Compute C_row_ptr = C + i * nj * 8
    movq %rdi, %rax
    imulq %r13, %rax      # rax = i * nj
    leaq (%r8, %rax, 8), %r9  # r9 = C_row_ptr (byte address)

    # Scale C row by beta
    xorq %rax, %rax       # j = 0
    movq %r13, %rcx       # rcx = nj
    shrq $2, %rcx         # rcx = nj / 4
    testq %rcx, %rcx
    jz .L_scale_rem
.L_scale_vec:
    vmovupd (%r9, %rax, 8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9, %rax, 8)
    addq $4, %rax
    decq %rcx
    jnz .L_scale_vec
.L_scale_rem:
    movq %r13, %rcx
    andq $3, %rcx
    jz .L_scale_done
.L_scale_scalar:
    movsd (%r9, %rax, 8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r9, %rax, 8)
    incq %rax
    decq %rcx
    jnz .L_scale_scalar
.L_scale_done:

    # Compute A_row_ptr = A + i * nk * 8
    movq %rdi, %rax
    imulq %r14, %rax
    leaq (%r15, %rax, 8), %rsi  # rsi = A_row_ptr (reuse rsi)

    # Middle loop k
    xorq %rdx, %rdx       # rdx = k = 0
.L_loop_k:
    cmpq %r14, %rdx
    jge .L_end_k

    # Load A[i, k], broadcast * alpha
    movsd (%rsi, %rdx, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmulpd %ymm2, %ymm4, %ymm4   # ymm4 = alpha * A[i,k]

    # B_row_ptr = B + k * nj * 8
    movq %rdx, %rax
    imulq %r13, %rax
    leaq (%rbx, %rax, 8), %rax    # rax = B_row_ptr

    # Inner loop j (vectorized)
    xorq %rcx, %rcx       # rcx = j = 0
    movq %r13, %rdi       # rdi = nj (clobbers i! Save i first)
    # PROBLEM: rdi holds i (outer loop). We need nj/4.
    # Register pressure high.
    # Save i to stack or free register.
    # Free regs: r10, r11, r12, r13, r14, r15, rbx, r8, r9, rbp.
    # r12=ni, r13=nj, r14=nk, r15=A, rbx=B, r8=C, r9=C_row.
    # r10=4, r11=8.
    # We can use r10 for loop counter? No, constant.
    # Use stack slot for i? Or move i to r11?
    # r11 is 8. We can reload 8.
    # Let's save i to stack: -24(%rsp)
    movq %rdi, -24(%rsp)  # Save i
    shrq $2, %rdi         # rdi = nj / 4
    testq %rdi, %rdi
    jz .L_inner_rem
.L_inner_vec:
    vmovupd (%r9, %rcx, 8), %ymm5     # Load C
    vfmadd231pd (%rax, %rcx, 8), %ymm4, %ymm5 # C += Aik * B
    vmovupd %ymm5, (%r9, %rcx, 8)     # Store C
    addq $4, %rcx
    decq %rdi
    jnz .L_inner_vec
.L_inner_rem:
    movq -24(%rsp), %rdi  # Restore i
    movq %r13, %rdi       # rdi = nj
    andq $3, %rdi
    jz .L_inner_done
    # Scalar remainder
    # rdi = count, rcx = j_start
.L_inner_scalar:
    movsd (%r9, %rcx, 8), %xmm5
    movsd (%rax, %rcx, 8), %xmm6
    mulsd %xmm4, %xmm6    # xmm4 is ymm4 low? No, ymm4 is broadcast. xmm4 holds Aik*alpha.
    addsd %xmm6, %xmm5
    movsd %xmm5, (%r9, %rcx, 8)
    incq %rcx
    decq %rdi
    jnz .L_inner_scalar
.L_inner_done:
    movq -24(%rsp), %rdi  # Restore i (already done above, but safe)

    incq %rdx             # k++
    jmp .L_loop_k
.L_end_k:

    incq %rdi             # i++
    jmp .L_loop_i
.L_end_i:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemm, .-gemm

