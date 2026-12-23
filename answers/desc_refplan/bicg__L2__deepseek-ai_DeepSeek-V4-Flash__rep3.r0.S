    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Load r (7th argument) from stack
    movq 8(%rsp), %r10

    # Save callee-saved registers (if used)
    # We plan to use only caller-saved, so none needed.

    # ---------- Clear s (m elements) ----------
    xorl %eax, %eax
    movq %rdi, %r11          # r11 = m
    andq $-4, %r11           # r11 = m & ~3

    # Vector clear (4 at a time)
    vxorps %ymm0, %ymm0, %ymm0
    xorl %ecx, %ecx          # use offset

clear_vec:
    cmpq %r11, %rcx
    jae clear_scalar
    vmovups %ymm0, (%rsi, %rcx, 8)   # s is in rsi? Wait—mis-assignment!
    # Actually s is in %rcx at entry, but we overwrote rcx. Fix: move s first.
    # Correct approach: Save s pointer into a register.
    # We'll do this below in the main implementation.
    # For now, let's rewrite from scratch with correct register mapping.

    # --- Correct register mapping ---
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack = r
    # We'll move s into r11, p into r12, etc. But r12 is callee-saved, so save it.

    # Save callee-saved registers we will use: r12, r13, r14, r15
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # r12 = m
    movq %rsi, %r13          # r13 = n
    movq %rdx, %r14          # r14 = A pointer (current row)
    movq %rcx, %r15          # r15 = s pointer
    movq %r8, %r8            # keep q in r8
    movq %r9, %r9            # keep p in r9
    movq 8(%rsp), %r10       # r = r10

    # ---------- Step 1: Clear s ----------
    xorl %eax, %eax
    movq %r12, %r11
    andq $-4, %r11            # r11 = m & ~3

    vxorps %ymm0, %ymm0, %ymm0
    movq %r15, %rdi
    xorl %ecx, %ecx

clear_vec:
    cmpq %r11, %rcx
    jae clear_scalar
    vmovups %ymm0, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp clear_vec

clear_scalar:
    cmpq %r12, %rcx
    jae clear_done
    movl $0, (%rdi,%rcx,8)
    incq %rcx
    jmp clear_scalar

clear_done:

    # ---------- Step 2: Main loop over rows ----------
    xorl %ebx, %ebx           # row counter (i)

row_loop:
    cmpq %r13, %rbx
    jae finish

    # Clear ymm2 accumulator for q[i]
    vxorps %ymm2, %ymm2, %ymm2

    # Broadcast r[i]
    vbroadcastsd (%r10,%rbx,8), %ymm3

    # Vector part: j = 0 .. r11-1
    xorl %ecx, %ecx           # j = 0

    cmpq %r11, %rcx
    jae scalar_part

vec_loop:
    # 4 elements: j, j+1, j+2, j+3
    # Load A[i][j..j+3] (from r14, offset 8*rcx)
    vmovupd (%r14,%rcx,8), %ymm4
    # Load p[j..j+3]
    vmovupd (%r9,%rcx,8), %ymm5
    # qdot: ymm2 += A * p
    vmulpd %ymm4, %ymm5, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2

    # s[j..j+3] += A * r[i]
    vmulpd %ymm4, %ymm3, %ymm6
    vmovupd (%r15,%rcx,8), %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r15,%rcx,8)

    addq $4, %rcx
    cmpq %r11, %rcx
    jb vec_loop

scalar_part:
    # Reduce ymm2 to scalar sum
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    # Now lower 64 bits have sum (but need to extract)
    vmovq %xmm2, %rax
    # Also need upper part? Actually after 2 hadds, all four are summed into lower.
    # Double-check: vhaddpd xmm, xmm, xmm does horizontal add within 128-bit lanes,
    # so after first, ymm2 = [a+b, c+d, 0,0]? Actually for 256-bit, it does:
    # HADDPS ymm1, ymm2: (low lane) [a+b, c+d], (high lane) [e+f, g+h]
    # So we need two hadd on the full register to combine both halves.
    # Do:
    vperm2f128 $1, %ymm2, %ymm2, %ymm8
    vaddpd %ymm8, %ymm2, %ymm2
    vmovq %xmm2, %rax         # scalar sum in rax (lower 64 bits)

    # Scalar tail: j from r11 to m-1
    movq %r11, %rcx

scalar_tail:
    cmpq %r12, %rcx
    jae store_q

    # sum += A[i][j] * p[j]
    vmovsd (%r14,%rcx,8), %xmm4
    vmovsd (%r9,%rcx,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm6
    vaddsd %xmm6, %xmm2, %xmm2

    # s[j] += A[i][j] * r[i]
    vmulsd %xmm4, %xmm3, %xmm6
    vmovsd (%r15,%rcx,8), %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r15,%rcx,8)

    incq %rcx
    jmp scalar_tail

store_q:
    # Store q[i] = sum (rax)
    movq %rax, (%r8,%rbx,8)
    # Advance row pointer A by m*8
    imulq $8, %r12, %rax
    addq %rax, %r14
    # Increment r and q pointers
    addq $8, %r10
    addq $8, %r8
    # Next row
    incq %rbx
    jmp row_loop

finish:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
    .size bicg, .-bicg
