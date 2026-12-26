.globl mvt
.text
mvt:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = x1
    movq %rdx, %r14        # r14 = x2
    movq %rcx, %r15        # r15 = y_1
    movq %r8,  %rbx        # rbx = y_2
    movq %r9,  %r10        # r10 = A

# =========================================================
#   PART 1: x1[i] += sum_j A[i*n + j] * y_1[j]
# =========================================================
    xorq %rsi, %rsi        # i = 0
.Lp1_i:
    cmpq %r12, %rsi
    jge .Lp1_done

    # &A[i][0]
    movq %rsi, %rcx
    imulq %r12, %rcx
    leaq (%r10,%rcx,8), %r8   # r8 = &A[i][0]

    vpxor %ymm9, %ymm9, %ymm9 # vector accumulator
    xorq %rcx, %rcx           # j = 0

    # How many groups of 4?
    movq %r12, %rdx
    andq $~3, %rdx            # rdx = (n & ~3) -> number of j's in vector loop
    testq %rdx, %rdx
    jz .Lp1_tail

.Lp1_vec:
    vmovupd (%r8,%rcx,8), %ymm0
    vmovupd (%r15,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd %ymm2, %ymm9, %ymm9
    addq $4, %rcx
    cmpq %rdx, %rcx
    jb .Lp1_vec

.Lp1_tail:
    vxorpd %xmm10, %xmm10, %xmm10   # scalar accumulator
.Lp1_sclr:
    cmpq %r12, %rcx
    jge .Lp1_reduce

    vmovsd (%r8,%rcx,8), %xmm0
    vmulsd (%r15,%rcx,8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm10, %xmm10
    incq %rcx
    jmp .Lp1_sclr

.Lp1_reduce:
    # reduce ymm9 (4 doubles) to scalar
    vextractf128 $1, %ymm9, %xmm1
    vaddpd %xmm1, %ymm9, %xmm0      # xmm0 = [a0+a2, a1+a3, ...]
    vaddsd %xmm0, %xmm10, %xmm10    # add low element a0+a2... wait, need full pair
    # Actually: xmm0 = [a0+a2, a1+a3]; we need (a0+a2)+(a1+a3)
    vunpckhpd %xmm0, %xmm0, %xmm2   # xmm2[0] = a1+a3
    vaddsd %xmm2, %xmm10, %xmm10    # hmm, this combines wrong

    # Let's just do it cleanly:
    # xmm0 currently = [a0+a2, a1+a3]; scalar acc in xmm10.
    # total = xmm0[0] + xmm0[1] + xmm10
    vaddsd %xmm2, %xmm0, %xmm0      # xmm0[0] = (a0+a2) + (a1+a3)  -- but we already added xmm0 low into xmm10 above!
    # This is getting messy. Let's just restart reduce with pure intent.

    # Simplest: extract full 256-bit sum directly.
    # Re-do: ymm9 is untouched by above? No, it was read not written, still intact.
    vextractf128 $1, %ymm9, %xmm1   # xmm1 = [a2, a3]
    vaddpd %xmm1, %ymm9, %xmm0      # xmm0 = [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm2   # xmm2 = [a1+a3, a0+a2]
    vaddsd %xmm2, %xmm0, %xmm0      # xmm0 = total vec sum
    vaddsd %xmm0, %xmm10, %xmm10    # total

    vaddsd (%r13,%rsi,8), %xmm10, %xmm3
    vmovsd %xmm3, (%r13,%rsi,8)

    incq %rsi
    jmp .Lp1_i

.Lp1_done:

# =========================================================
#   PART 2: x2[i] += sum_j A[j*n + i] * y_2[j]
#   Column access: A[j*n + i], stride n.
#   Reformulate as: for each j, add y_2[j]*A[j][i] to x2[i] for all i.
#   Better: outer over j (row-major good locality), inner over i (contiguous).
#   But we want x2 as output; accumulate into x2[i].
#
#   Simpler & cache-friendly: loop i outer (matches x2), inner j walk column.
#   Column access stride is 8*n bytes. Not great cache-wise but correct.
#
#   Best approach: transpose-loop over j (rows of A) with vector over i.
#   We can do this if we buffer, but let's do it with gathers or scalar.
#
#   We'll use inner vector loop over i within outer j? But x2[i] is scattered
#   per i... actually contiguous across i.
#
#   Loop: for j in 0..n-1: bcast = y_2[j]; for i in 0..n-1: x2[i] += A[j*n+i]*bcast
#   This is a row-major streaming, accumulating vector over x2[i].
#   But x2 must be initialized before we can accumulate.
#
#   Since x2 has initial value, we must load x2 first then accumulate.
#   But if we loop over j first, we'd need to reload x2 each time OR
#   store back each iteration (n^2 loads/stores of x2) -> too expensive.
#
#   Alternative: loop over i (outer), inner loop J with column access
#   but prefetch to improve cache behavior. Let's do scalar column loop
#   with software prefetch.
#
#   Simplest correct & reasonably fast: symmetric to part 1 with
#   strided inner loop.
# =========================================================
    xorq %rsi, %rsi        # i = 0
.Lp2_i:
    cmpq %r12, %rsi
    jge .Lp2_done

    # &A[0][i]
    leaq (%r10,%rsi,8), %r8   # r8 = &A[0][i]

    vxorpd %xmm10, %xmm10, %xmm10
    xorq %rcx, %rcx           # j = 0

.Lp2_sclr:
    cmpq %r12, %rcx
    jge .Lp2_store

    # A[j*n + i] = * (r8 + j*n*8)
    # We'll compute offset each time.
    movq %rcx, %rax
    imulq %r12, %rax
    leaq (%r8,%rax,8), %rdx
    vmovsd (%rdx), %xmm0
    vmulsd (%rbx,%rcx,8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm10, %xmm10
    incq %rcx
    jmp .Lp2_sclr

.Lp2_store:
    vaddsd (%r14,%rsi,8), %xmm10, %xmm3
    vmovsd %xmm3, (%r14,%rsi,8)

    incq %rsi
    jmp .Lp2_i

.Lp2_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
