#include <sys/asm.h>

.text
.global bicg
.type bicg, @function

bicg:
    # ------------------------------------------------------------
    # Prologue: save callee‑saved registers (6 pushes, 48 bytes)
    # Stack is 16‑byte aligned after this because entry %rsp ≡ 8 (mod 16)
    # ------------------------------------------------------------
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # ------------------------------------------------------------
    # Load 7th argument (r) from stack BEFORE we pushed anything else.
    # At function entry: 8(%rsp) = return address, 16(%rsp) = r
    # After 6 pushes, original 16(%rsp) is now at 16(%rsp) + 48 = 64(%rsp)
    # But we load it *before* the pushes above? Wait, the code above already pushed.
    # Correction: The plan says "loaded from stack *before* pushes: mov 8(%rsp), %r10"
    # But the pushes are already done. So we need to load from 64(%rsp) now.
    # Actually, standard ABI: on entry, %rsp points to return address.
    # Arg 7 is at 8(%rsp) relative to entry %rsp.
    # After 6 pushes (48 bytes), entry %rsp = current %rsp + 48.
    # So arg 7 is at (current %rsp + 48) + 8 = current %rsp + 56.
    # ------------------------------------------------------------
    movq 56(%rsp), %r10       # r = 7th argument

    # ------------------------------------------------------------
    # Copy arguments into callee‑saved registers
    # ------------------------------------------------------------
    movq %rdi, %rbx           # m
    movq %rsi, %rbp           # n
    movq %rdx, %r12           # A
    movq %rcx, %r13           # s
    movq %r8,  %r14           # q
    movq %r9,  %r15           # p

    # ------------------------------------------------------------
    # Zero array s (length m, base r13)
    # ------------------------------------------------------------
    vxorpd %ymm0, %ymm0, %ymm0        # ymm0 = 0
    xorq %rdi, %rdi                   # index = 0
    movq %rbx, %rax
    shrq $2, %rax                     # m_vec = m / 4
    testq %rax, %rax
    jz 1f
.zero_s_vec:
    vmovupd %ymm0, (%r13,%rdi,8)      # store 4 zeros
    addq $4, %rdi
    decq %rax
    jnz .zero_s_vec
1:
    movq %rbx, %rax
    andq $3, %rax                     # m_rem = m % 4
    testq %rax, %rax
    jz 2f
.zero_s_scalar:
    vmovsd %xmm0, (%r13,%rdi,8)       # store 1 zero
    incq %rdi
    decq %rax
    jnz .zero_s_scalar
2:

    # ------------------------------------------------------------
    # Zero array q (length n, base r14)
    # ------------------------------------------------------------
    xorq %rdi, %rdi                   # index = 0
    movq %rbp, %rax
    shrq $2, %rax                     # n_vec = n / 4
    testq %rax, %rax
    jz 3f
.zero_q_vec:
    vmovupd %ymm0, (%r14,%rdi,8)
    addq $4, %rdi
    decq %rax
    jnz .zero_q_vec
3:
    movq %rbp, %rax
    andq $3, %rax                     # n_rem = n % 4
    testq %rax, %rax
    jz 4f
.zero_q_scalar:
    vmovsd %xmm0, (%r14,%rdi,8)
    incq %rdi
    decq %rax
    jnz .zero_q_scalar
4:

    # ------------------------------------------------------------
    # Pre‑compute inner loop bounds (constant for all rows)
    # ------------------------------------------------------------
    movq %rbx, %r9
    shrq $2, %r9                      # r9 = m_vec = m / 4
    movq %rbx, %r8
    andq $3, %r8                      # r8 = m_rem = m % 4

    # ------------------------------------------------------------
    # Outer loop over rows i = 0 .. n-1
    # ------------------------------------------------------------
    xorq %r11, %r11                   # i = 0
    movq %r12, %rax                   # row_A = A + i*m*8  (starts at A)

.outer_loop:
    # Broadcast r[i] to ymm0
    vmovsd (%r10,%r11,8), %xmm0       # load r[i]
    vbroadcastsd %xmm0, %ymm0         # ymm0 = {r[i], r[i], r[i], r[i]}

    # Clear vector accumulator for q[i]
    vxorpd %ymm4, %ymm4, %ymm4        # ymm4 = 0

    # Set up inner pointers
    movq %rax, %rsi                   # A chunk pointer
    movq %r15, %rcx                   # p chunk pointer
    movq %r13, %rdx                   # s chunk pointer

    # --------------------------------------------------------
    # Inner vector loop (j = 0 .. m_vec-1, step 4)
    # --------------------------------------------------------
    xorq %rdi, %rdi                   # inner index = 0
    testq %r9, %r9
    jz .inner_scalar                  # skip if m_vec == 0

.inner_vec_loop:
    vmovupd (%rsi), %ymm1             # load A[i*m + j .. j+3]
    vmovupd (%rcx), %ymm2             # load p[j .. j+3]
    vmulpd %ymm1, %ymm2, %ymm3        # A * p
    vaddpd %ymm3, %ymm4, %ymm4        # accumulate q[i] partials

    vmulpd %ymm0, %ymm1, %ymm5        # r[i] * A
    vmovupd (%rdx), %ymm6             # load s[j .. j+3]
    vaddpd %ymm5, %ymm6, %ymm6        # s += r[i] * A
    vmovupd %ymm6, (%rdx)             # store back to s

    addq $32, %rsi                    # advance by 4*8 bytes
    addq $32, %rcx
    addq $32, %rdx
    incq %rdi
    cmpq %r9, %rdi
    jl .inner_vec_loop

    # --------------------------------------------------------
    # Reduce ymm4 (4 partial sums) to scalar in xmm4
    # --------------------------------------------------------
    vextractf128 $1, %ymm4, %xmm5     # high 128 bits
    vaddpd %xmm5, %xmm4, %xmm4        # add low + high
    vhaddpd %xmm4, %xmm4, %xmm4       # horizontal add -> sum in low 64 bits

.inner_scalar:
    # --------------------------------------------------------
    # Scalar remainder loop (m_rem iterations, 0..3)
    # --------------------------------------------------------
    movq %r8, %rdi                    # remainder count
    testq %rdi, %rdi
    jz .store_q

.scalar_loop:
    vmovsd (%rsi), %xmm1              # A element
    vmovsd (%rcx), %xmm2              # p element
    vmulsd %xmm1, %xmm2, %xmm3        # A * p
    vaddsd %xmm3, %xmm4, %xmm4        # accumulate q[i]

    vmovsd (%rdx), %xmm5              # s element
    vmulsd %xmm0, %xmm1, %xmm6        # r[i] * A (xmm0 has r[i] in low lane)
    vaddsd %xmm6, %xmm5, %xmm5        # s += r[i] * A
    vmovsd %xmm5, (%rdx)              # store updated s

    addq $8, %rsi
    addq $8, %rcx
    addq $8, %rdx
    decq %rdi
    jnz .scalar_loop

.store_q:
    # Store final q[i]
    vmovsd %xmm4, (%r14,%r11,8)

    # Advance to next row
    incq %r11
    leaq (%rax,%rbx,8), %rax          # row_A += m*8 bytes
    cmpq %rbp, %r11
    jl .outer_loop

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size bicg, .-bicg
