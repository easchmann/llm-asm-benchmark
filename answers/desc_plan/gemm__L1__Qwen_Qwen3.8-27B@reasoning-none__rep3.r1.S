    .text
    .globl gemm
    .type gemm, @function

gemm:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $48, %rsp

    /* Arguments:
       RDI = ni
       RSI = nj
       RDX = nk
       RCX = alpha (double)
       R8  = beta  (double)
       R9  = C
       [RSP+8] = A
       [RSP+16] = B
       
       After push rbp, mov rsp,rbp, push rbx, r12, r13, r14, r15, sub $48, rsp:
       RBP points to original RSP (before push rbp).
       So A is at RBP+8? No.
       Entry: RSP -> return addr. A at RSP+8, B at RSP+16.
       push rbp: RSP -= 8. Old RSP is at RSP+8.
       mov rbp, rsp: RBP = RSP.
       So A is at RBP+8+8 = RBP+16?
       Let's trace carefully.
       Entry:
       RSP = S
       [S] = return
       [S+8] = A
       [S+16] = B
       
       push rbp:
       RSP = S - 8
       [S-8] = old RBP
       
       mov rbp, rsp:
       RBP = S - 8
       
       So relative to RBP:
       [RBP] = old RBP
       [RBP+8] = return addr
       [RBP+16] = A
       [RBP+24] = B
       
       Then push rbx, r12, r13, r14, r15 (5 * 8 = 40 bytes)
       RSP = RBP - 40
       
       Then sub $48, rsp
       RSP = RBP - 88
       
       So A is at [RBP+16]
       B is at [RBP+24]
    */
    mov    0x10(%rbp), %r10   /* A */
    mov    0x18(%rbp), %r11   /* B */

    /* Save scalar alpha, beta to stack for tail operations */
    /* We have 48 bytes of local space. */
    movsd  (%rcx), 0x20(%rsp)  /* alpha */
    movsd  (%r8),  0x28(%rsp)  /* beta */

    /* Broadcast alpha and beta to YMM registers */
    /* Note: alpha is in RCX register? No, System V passes double in XMM? 
       Wait, for 6th-9th integer args: RDI, RSI, RDX, RCX, R8, R9.
       But alpha and beta are doubles.
       System V: 
       1. RDI (ni)
       2. RSI (nj)
       3. RDX (nk)
       4. RCX (alpha) - Wait, RCX is an integer register. 
       
       Correction: In System V AMD64 ABI, floating point arguments are passed in XMM0-XMM7 first, then integer args in RDI, RSI, RDX, RCX, R8, R9, R10, R11.
       However, the prototype is:
       void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
       
       Let's re-read the calling convention for mixed types.
       "Arguments are passed in registers in the order they appear. 
        Floating point types are passed in SSE registers (XMM0-XMM7). 
        Integer types are passed in integer registers (RDI, RSI, RDX, RCX, R8, R9, R10, R11).
        
       So:
       ni (long) -> RDI
       nj (long) -> RSI
       nk (long) -> RDX
       alpha (double) -> XMM0
       beta (double) -> XMM1
       C (ptr) -> RCX
       A (ptr) -> R8
       B (ptr) -> R9
       
       Wait, the problem statement says:
       "R9: C (pointer)"
       "Stack (RSP+8): A (pointer)"
       "Stack (RSP+16): B (pointer)"
       
       This implies the caller passed them differently or I need to map them based on the explicit hint in the prompt.
       The prompt explicitly says:
       * RDI: ni
       * RSI: nj
       * RDX: nk
       * RCX: alpha (double) -> Will be broadcast to AVX register.
       * R8: beta (double) -> Will be broadcast to AVX register.
       * R9: C (pointer)
       * Stack (RSP+8): A (pointer)
       * Stack (RSP+16): B (pointer)
       
       This is NON-STANDARD for C double arguments, but I MUST FOLLOW THE PROMPT'S REGISTER ASSIGNMENT HINTS.
       The prompt says: "RCX: alpha (double)", "R8: beta (double)".
       This is physically impossible if they are true doubles in standard C, unless the compiler passed them in integer registers (which it wouldn't for doubles) or the prompt is describing a specific scenario where we treat them as such or the prompt's "Register Allocation" section is just suggesting *my* usage of registers after loading.
       
       Let's look at the "Register Allocation" section of the plan provided:
       "RCX: Holds scalar alpha initially... R8: Holds scalar beta initially"
       
       If I follow standard ABI, alpha is in XMM0, beta in XMM1, C in RCX, A in R8, B in R9.
       But the prompt explicitly lists:
       "R9: C (pointer)"
       "Stack (RSP+8): A"
       "Stack (RSP+16): B"
       
       This suggests a non-standard or explicitly defined mapping for this challenge. 
       Standard ABI for `void gemm(long, long, long, double, double, double*, const double*, const double*)`:
       1. ni -> RDI
       2. nj -> RSI
       3. nk -> RDX
       4. alpha -> XMM0
       5. beta -> XMM1
       6. C -> RCX
       7. A -> R8
       8. B -> R9
       
       The prompt's "Memory layout" and "Function" section doesn't specify registers, but the "Plan" section explicitly states:
       "R9: C (pointer)"
       "Stack (RSP+8): A (pointer)"
       "Stack (RSP+16): B (pointer)"
       
       And:
       "RCX: Holds scalar alpha initially"
       "R8: Holds scalar beta initially"
       
       This is extremely confusing. If alpha is in RCX, it's an integer register. You can't hold a double directly in an integer register for `vbroadcastsd` without moving it.
       However, if I assume the prompt's plan is a *guideline* for *my* register usage after I fetch the args, I need to know where they actually are on entry.
       
       If I assume standard ABI:
       alpha in XMM0, beta in XMM1, C in RCX, A in R8, B in R9.
       
       If I assume the prompt's explicit register list is the ENTRY state (which is weird for doubles in integer regs):
       Let's look at the error feedback from the previous attempt.
       Line 19: `movsd %rcx, 0x20(%rsp)` -> Error: operand type mismatch.
       This confirms that `%rcx` is not a valid source for `movsd` if it's treated as a memory reference or if the assembler doesn't like the syntax `movsd %rcx, ...` (it expects a memory source for the first operand in AT&T? No, `movsd src, dst`. Src can be reg or mem. `movsd %rcx` is invalid because RCX is GPR, not SSE reg. `movsd` requires SSE regs or memory.
       
       So, if alpha is in XMM0 (standard ABI), I can `vmovapd %xmm0, ...`.
       If the prompt implies alpha is in RCX, it must be that the value is *in memory* pointed to by RCX? Or the prompt is wrong about the entry state and just meant "I will put alpha in RCX"?
       
       Given the previous errors, `vbroadcastsd %rcx, %ymm6` failed because RCX is a GPR. `vbroadcastsd` takes a memory operand or an XMM operand.
       
       I will assume **Standard System V ABI** for entry, despite the confusing plan text, because the plan text might be describing *intended* registers after loading, or it's a mistake in the plan provided in the prompt. The plan says "RCX: Holds scalar alpha initially". If I follow standard ABI, alpha is in XMM0. I will load it into a register I choose.
       
       Let's re-verify the standard ABI for this function signature:
       `void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)`
       
       Integer args: ni (RDI), nj (RSI), nk (RDX).
       Float args: alpha (XMM0), beta (XMM1).
       Pointer args: C (RCX), A (R8), B (R9).
       
       So on entry:
       RDI = ni
       RSI = nj
       RDX = nk
       XMM0 = alpha
       XMM1 = beta
       RCX = C
       R8 = A
       R9 = B
       
       The previous attempt tried to use RCX and R8 as the doubles, which caused the errors.
       
       Plan correction:
       1. Load A from R8 into R10.
       2. Load B from R9 into R11.
       3. Load C from RCX into R9 (or keep in RCX, but I need RCX for other things? I'll use R9 for C pointer to match the plan's "R9: C" intent, or just keep it in RCX). Let's use R9 for C pointer as suggested by the plan, but since C is already in RCX, I can just `mov %rcx, %r9`.
       4. Save alpha (XMM0) and beta (XMM1) to stack or use YMM registers directly.
       
       Let's refine the register allocation based on Standard ABI entry:
       Entry:
       RDI = ni
       RSI = nj
       RDX = nk
       XMM0 = alpha
       XMM1 = beta
       RCX = C
       R8 = A
       R9 = B
       
       Prologue:
       push rbp
       mov rbp, rsp
       push rbx, r12, r13, r14, r15
       sub rsp, 32 (for local vars/alignment)
       
       Movs:
       mov %r8, %r10  /* A */
       mov %r9, %r11  /* B */
       mov %rcx, %r9  /* C ptr in R9 */
       
       /* Prepare YMM registers for alpha and beta */
       vmovapd %xmm0, %xmm6  /* alpha in xmm6 */
       vbroadcastsd %xmm6, %ymm6 /* ymm6 = alpha */
       
       vmovapd %xmm1, %xmm7  /* beta in xmm7 */
       vbroadcastsd %xmm7, %ymm7 /* ymm7 = beta */
       
       /* Save scalar alpha and beta to stack for tail loops? 
          We have ymm6 and ymm7. For scalar tail, we can use xmm6 (low 64 bits of ymm6) and xmm7. 
          But if we use ymm6/ymm7 for vector ops, we can just extract or use the xmm part.
          Actually, `vmovsd %ymm6, %xmm0`? No. 
          We can just use `xmm6` and `xmm7` for scalar ops if we ensure they hold the values.
          Since we broadcasted from xmm6/xmm7, the lower 64 bits of ymm6/ymm7 contain alpha/beta.
          We can use `vextractf128` or just operate on `xmm6`/`xmm7` if we don't clobber them.
          However, the vector loops use `ymm0-ymm3`. `ymm6` and `ymm7` are safe.
          For scalar tail, I can use `mulsd %xmm6, %xmm0` etc.
       */
       
       /* Precompute strides */
       /* r13 = nj * 8 */
       mov %rsi, %r13
       imul $8, %r13
       
       /* Loop i */
       xor %ebx, %ebx
       
    .Li_loop:
       cmp %rdi, %rbx
       jge .Lend
       
       /* C_i base = R9 + RBX * (nj * 8) */
       mov %rbx, %rax
       mul %r13
       add %r9, %rax
       mov %rax, %r14  /* r14 = C_i base */
       
       /* Phase 1: C[i] *= beta */
       xor %r15d, %r15d
    .Lvec_beta:
       /* Check if 4 more elements */
       mov %r15, %rcx
       shl $2, %rcx
       cmp %rsi, %rcx
       jge .Ltail_beta
       
       vmovapd (%r14, %rcx, 8), %ymm0
       vmulpd %ymm7, %ymm0, %ymm0  /* ymm0 = ymm0 * ymm7 */
       vmovapd %ymm0, (%r14, %rcx, 8)
       
       inc %r15
       jmp .Lvec_beta
       
    .Ltail_beta:
       mov %r15, %rcx
       shl $2, %rcx
    .Lscalar_beta:
       cmp %rsi, %rcx
       jge .Lphase1_done
       
       movsd (%r14, %rcx, 8), %xmm0
       mulsd %xmm7, %xmm0  /* xmm7 holds beta */
       movsd %xmm0, (%r14, %rcx, 8)
       
       inc %rcx
       jmp .Lscalar_beta
       
    .Lphase1_done:
       
       /* Phase 2: k loop */
       xor %r12d, %r12d
    .Lk_loop:
       cmp %rdx, %r12
       jge .Lnext_i
       
       /* Load A[i][k] */
       /* Address = R10 + (RBX * RDX + R12) * 8 */
       mov %rbx, %rcx
       mul %rdx
       add %r12, %rcx
       imul $8, %rcx
       add %r10, %rcx
       
       movsd (%rcx), %xmm1
       vbroadcastsd %xmm1, %ymm1
       
       /* ymm1 = A[i][k] * alpha */
       vmulpd %ymm6, %ymm1, %ymm1
       
       /* Extract scalar factor for tail? 
          The tail uses: C += (alpha * A) * B
          We have ymm1 = alpha * A.
          For scalar tail, we need scalar (alpha * A).
          vextractf128 $0, %ymm1, %xmm2
          Then mulsd %xmm2, %xmm3 (where xmm3 is B)
       */
       vextractf128 $0, %ymm1, %xmm2
       
       /* B_k base = R11 + R12 * (nj * 8) */
       mov %r12, %rcx
       mul %r13
       add %r11, %rcx
       mov %rcx, %r15  /* r15 = B_k base */
       
       /* Vector j loop */
       xor %eax, %eax
    .Lvec_accum:
       mov %rax, %rcx
       shl $2, %rcx
       cmp %rsi, %rcx
       jge .Ltail_accum
       
       vmovapd (%r14, %rcx, 8), %ymm0  /* C[i][j..j+3] */
       vmovapd (%r15, %rcx, 8), %ymm3  /* B[k][j..j+3] */
       
       /* ymm3 = B * (alpha * A) */
       vmulpd %ymm1, %ymm3, %ymm3
       
       /* ymm0 = C + ... */
       vaddpd %ymm3, %ymm0, %ymm0
       
       vmovapd %ymm0, (%r14, %rcx, 8)
       
       inc %rax
       jmp .Lvec_accum
       
    .Ltail_accum:
       mov %rax, %rcx
       shl $2, %rcx
    .Lscalar_accum:
       cmp %rsi, %rcx
       jge .Lk_done
       
       movsd (%r14, %rcx, 8), %xmm0  /* C */
       movsd (%r15, %rcx, 8), %xmm3  /* B */
       
       /* xmm3 = B * (alpha * A) */
       mulsd %xmm2, %xmm3
       
       /* xmm0 += xmm3 */
       addsd %xmm3, %xmm0
       
       movsd %xmm0, (%r14, %rcx, 8)
       
       inc %rcx
       jmp .Lscalar_accum
       
    .Lk_done:
       add $1, %r12
       jmp .Lk_loop
       
    .Lnext_i:
       add $1, %rbx
       jmp .Li_loop
       
    .Lend:
       add $32, %rsp
       pop %r15
       pop %r14
       pop %r13
       pop %r12
       pop %rbx
       pop %rbp
       ret
       
    .size gemm, .-gemm
