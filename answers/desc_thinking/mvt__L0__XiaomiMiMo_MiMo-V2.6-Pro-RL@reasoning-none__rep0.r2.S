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

    leaq (%rsi, %rsi, 2), %rax    # = i*3
    leaq (%rax, %rsi), %rcx       # = i*4  (rcx = i*4)
    movq %rsi, %rdx
    imulq %r12, %rdx              # rdx = i*n
    leaq (%r10, %rdx, 8), %r8     # r8 = &A[i][0]

    vpxor %ymm9, %ymm9, %ymm9     # ymm9 = 0
    xorq %rcx, %rcx               # j = 0

    movq %r12, %rdx
    andq $~3, %rdx                # rdx = (n & ~3)
    testq %rdx, %rdx
    jz .Lp1_rest

.Lp1_vec:
    vmovupd (%r8,%rcx,8), %ymm0
    vmovupd (%r15,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd %ymm2, %ymm9, %ymm9
    addq $4, %rcx
    cmpq %rdx, %rcx
    jb .Lp1_vec

.Lp1_rest:
    # reduce vector accumulator: ymm9 = [a0,a1,a2,a3]
    vextractf128 $1, %ymm9, %xmm1   # xmm1 = [a2,a3]
    vaddpd %xmm1, %xmm9, %xmm0      # xmm0 = [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm2   # xmm2[0] = a1+a3
    vaddsd %xmm2, %xmm0, %xmm0      # xmm0[0] = a0+a2+a1+a3
    vmovsd %xmm0, %xmm10            # xmm10 = scalar accumulator

    # scalar tail
.Lp1_sclr:
    cmpq %r12, %rcx
    jge .Lp1_store

    vmovsd (%r8,%rcx,8), %xmm0
    vmulsd (%r15,%rcx,8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm10, %xmm10
    incq %rcx
    jmp .Lp1_sclr

.Lp1_store:
    vaddsd (%r13,%rsi,8), %xmm10, %xmm3
    vmovsd %xmm3, (%r13,%rsi,8)

    incq %rsi
    jmp .Lp1_i

.Lp1_done:

# =========================================================
#   PART 2: x2[i] += sum_j A[j*n + i] * y_2[j]
#   Outer loop j (row-major good locality), vectorize over i.
#   Initialize x2[i] from x2, then accumulate across all j.
#   Actually we accumulate per j and store back at the end.
#   To avoid n^2 x2 load/store, buffer the accumulation in
#   an on-stack temporary? We don't allocate.
#   Alternative: loop i as outer (like part 1) but column access.
#
#   Use: for j in 0..n-1 { broadcast y_2[j]; for i in 0..n-1 step 4 { x2[i] += A[j*n+i]*b } }
#   This loads x2 vector each iteration (n times per i-vector). Total x2 loads = n * (n/4) = n^2/4.
#   Might be OK, definitely correct. Let's do this.
# =========================================================
    movq %r14, %r11  # will use r11 as x2 pointer? Actually r14 is x2.

    xorq %rdi, %rdi        # j = 0
.Lp2_j:
    cmpq %r12, %rdi
    jge .Lp2_done

    # broadcast y_2[j]
    vbroadcastsd (%rbx, %rdi, 8), %ymm1

    # r8 = &A[j*n] = &A[j*n + 0]
    movq %rdi, %rdx
    imulq %r12, %rdx
    leaq (%r10, %rdx, 8), %r8   # r8 = &A[j][0]

    xorq %rcx, %rcx  # i = 0
    movq %r12, %r9
    andq $~3, %r9   # vector limit
    testq %r9, %r9
    jz .Lp2_rest

.Lp2_vec:
    vmovupd (%r14, %rcx, 8), %ymm2       # x2[i..i+3]
    vmovupd (%r8, %rcx, 8), %ymm0        # A[j][i..i+3]
    vmulpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r14, %rcx, 8)
    addq $4, %rcx
    cmpq %r9, %rcx
    jb .Lp2_vec

.Lp2_rest:
    cmpq %r12, %rcx
    jge .Lp2_next

.Lp2_sclr:
    vmovsd (%r14, %rcx, 8), %xmm2
    vmovsd (%r8, %rcx, 8), %xmm0
    vmulsd %xmm0, %xmm1, %xmm3   # xmm1 was ymm1's low; fine
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r14, %rcx, 8)
    incq %rcx
    cmpq %r12, %rcx
    jb .Lp2_sclr

.Lp2_next:
    incq %rdi
    jmp .Lp2_j

.Lp2_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
