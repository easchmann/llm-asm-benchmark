.section .text
.global gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)

gemver:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Argument mapping (System V AMD64 ABI)
    # RDI = n, RSI = alpha, RDX = beta
    # RCX = A, R8 = u1, R9 = v1
    # Stack: [RBP+16] = u2, [RBP+24] = v2, [RBP+32] = w, [RBP+40] = x, [RBP+48] = y, [RBP+56] = z

    movq %rdi, %rbx          # %rbx = n
    movsd %xmm0, %xmm13      # %xmm13 = alpha
    movsd %xmm1, %xmm14      # %xmm14 = beta
    movq %rcx, %r12          # %r12 = A
    movq %r8, %r13           # %r13 = u1
    movq %r9, %r14           # %r14 = v1

    movq 16(%rbp), %r8       # u2
    movq 24(%rbp), %r9       # v2
    movq 32(%rbp), %r10      # w
    movq 40(%rbp), %r11      # x
    movq 48(%rbp), %r15      # y
    movq 56(%rbp), %rdi      # z (reuse rdi)

    testq %rbx, %rbx
    jle .L_epilogue          # n <= 0 check (though n >= 1 per spec)

    # ============================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Vectorized over j (columns) with step 4 (AVX2, 256-bit = 4 doubles)
    # ============================================================
    xorl %eax, %eax          # i = 0
.L_outer_i1:
    # Broadcast u1[i] and u2[i]
    vmovsd (%r13,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0        # ymm0 = u1[i]
    vmovsd (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1        # ymm1 = u2[i]

    xorl %ecx, %ecx          # j = 0
.L_inner_j1:
    # Load v1[j:j+3], v2[j:j+3]
    vmovupd (%r14,%rcx,8), %ymm2
    vmovupd (%r9,%rcx,8), %ymm3

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    vmulpd %ymm2, %ymm0, %ymm2
    vmulpd %ymm3, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2       # ymm2 = update vector

    # Load A[i][j:j+3], add update, store
    vmovupd (%r12,%rax,8,%rcx,8), %ymm3   # A is row-major: A + i*n*8 + j*8. Base r12. Offset = i*8 (scaled by n? No).
    # Wait: Addressing A[i*n + j]. Row i starts at A + i*n*8.
    # We need base pointer for row i.
    # Let's compute row_base = A + i*n*8 once per outer loop.

    # Correction on addressing:
    # A is at %r12. Row i starts at %r12 + %rbx*%rax*8? No, n is in %rbx. i is in %rax.
    # Row start = A + i * n * 8.
    # Element j = Row start + j * 8.
    # We can keep row base in a register.
    # Let's restructure inner loop addressing.

    # Actually, standard addressing: base + index*scale + disp.
    # A[i*n + j] = A + (i*n + j)*8 = A + i*n*8 + j*8.
    # We can put A + i*n*8 in a register (e.g., %rsi) inside outer loop.
    # Then access (%rsi, %rcx, 8).

    # Let's restart Phase 1 with correct addressing.

    jmp .L_phase1_setup  # Jump to corrected code

.L_phase1_continue:
    addq $4, %rcx
    cmpq %rbx, %rcx
    jb .L_inner_j1

    # Remainder loop for j (if n % 4 != 0)
    cmpq %rbx, %rcx
    jge .L_outer_i1_next
.L_rem_j1:
    vmovsd (%r14,%rcx,8), %xmm2
    vmovsd (%r9,%rcx,8), %xmm3
    vmulsd %xmm0, %xmm2, %xmm2
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd (%r12,%rax,8,%rcx,8), %xmm3  # Wait, A + i*n*8 + j*8. Need row base.
    # Addressing issue persists. Must fix base register usage.

    # Let's write the whole function cleanly.

    jmp .L_restart

# --- Full Restart ---
.section .text
.global gemver
.type gemver, @function

gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Args
    movq %rdi, %rbx          # n
    movsd %xmm0, %xmm13      # alpha
    movsd %xmm1, %xmm14      # beta
    movq %rcx, %r12          # A
    movq %r8, %r13           # u1
    movq %r9, %r14           # v1
    movq 16(%rbp), %r8       # u2
    movq 24(%rbp), %r9       # v2
    movq 32(%rbp), %r10      # w
    movq 40(%rbp), %r11      # x
    movq 48(%rbp), %r15      # y
    movq 56(%rbp), %rdi      # z

    testq %rbx, %rbx
    jle .L_epilogue

    # ============================================================
    # Phase 1: A += u1*v1^T + u2*v2^T
    # Outer loop i, Inner loop j (vectorized by 4)
    # ============================================================
    xorl %eax, %eax          # i = 0
.L_p1_outer:
    # Compute row base pointer: A + i * n * 8
    leaq (%r12,%rax,8), %rsi      # rsi = A + i*8 (WRONG. Need i*n*8)
    # n is in %rbx. i in %rax.
    # We need multiplication. imulq %rbx, %rax -> result in %rax? No, destroys i.
    # Use %rcx for temp.
    movq %rax, %rcx
    imulq %rbx, %rcx         # %rcx = i * n
    leaq (%r12,%rcx,8), %rsi # %rsi = RowBase = A + i*n*8

    # Broadcast u1[i], u2[i]
    vmovsd (%r13,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovsd (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorl %ecx, %ecx          # j = 0
.L_p1_inner_vec:
    # Load v1[j..j+3], v2[j..j+3]
    vmovupd (%r14,%rcx,8), %ymm2
    vmovupd (%r9,%rcx,8), %ymm3

    # FMA: u1*v1 + u2*v2
    vmulpd %ymm2, %ymm0, %ymm2
    vfmadd231pd %ymm3, %ymm1, %ymm2   # ymm2 = u1*v1 + u2*v2

    # Load A[row][j..j+3], add, store
    vmovupd (%rsi,%rcx,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rcx,8)

    addq $4, %rcx
    cmpq %rbx, %rcx
    jb .L_p1_inner_vec

    # Remainder loop
    movq %rcx, %rdx          # j
.L_p1_inner_rem:
    cmpq %rbx, %rdx
    jge .L_p1_outer_next
    vmovsd (%r14,%rdx,8), %xmm2
    vmovsd (%r9,%rdx,8), %xmm3
    vmulsd %xmm0, %xmm2, %xmm2
    vfmadd231sd %xmm3, %xmm1, %xmm2
    vmovsd (%rsi,%rdx,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rsi,%rdx,8)
    incq %rdx
    jmp .L_p1_inner_rem

.L_p1_outer_next:
    incq %rax
    cmpq %rbx, %rax
    jb .L_p1_outer

    # ============================================================
    # Phase 2: x <- x + beta * A^T * y
    # x[i] += beta * sum_j A[j][i] * y[j]
    # Loop i (outer), j (inner). Access A column-wise (strided).
    # Vectorize inner loop j by 4. Load y[j..j+3], A[j][i] (strided).
    # Strided load is slow. Transpose conceptually?
    # Since we write to x[i] (scalar per outer iter), we can accumulate in ymm.
    # For each i, we sum over j.
    # Inner loop j step 4.
    # Load y[j:j+3] (contiguous).
    # Load A[j*n + i] for j, j+1, j+2, j+3. These are separated by n*8 bytes.
    # Use vmovupd for each? Or gather? AVX2 has vgatherdpd.
    # vgatherdpd: load 4 doubles from base + indices*scale.
    # Indices: j, j+1, j+2, j+3 scaled by n*8? No, scale is 1,2,4,8.
    # Address = base + index * scale. Base = A + i*8. Index = j*n. Scale = 8.
    # Indices vector = [j*n, (j+1)*n, (j+2)*n, (j+3)*n].
    # Generating indices costs instructions.
    # Alternative: Scalar load for A, vector for y? No.
    # Since n is runtime, maybe scalar inner loop is better for Phase 2/3? But req says use AVX2.
    # Let's use vgatherdpd for A column loads.
    # ymm4 = indices (j*n, (j+1)*n ...). We can compute incrementally.
    # Base address for column i: A_col = A + i*8.
    # vgatherdpd (%rax, %ymm4, 8), %ymm5  -> loads A_col[j*n*8] = A[(j*n)*8 + i*8]? No.
    # vgather: base + index * scale. Scale 8.
    # We want addresses: (A + i*8) + j*n*8, (A + i*8) + (j+1)*n*8 ...
    # Base = A + i*8. Indices = j*n, (j+1)*n ... Scale = 8.
    # So vgatherdpd (A + i*8, %ymm_indices, 8), %ymm_Acol.
    # Then vmulpd with y[j:j+3].
    # This is viable.

    # Setup for Phase 2
    vbroadcastsd %xmm14, %ymm14     # ymm14 = beta (broadcast)
    xorl %eax, %eax                 # i = 0
.L_p2_outer:
    # Accumulator for x[i]
    vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = sum (4 lanes, we only use lane 0 eventually, or horizontal add)
    # Actually we compute 4 partial sums for 4 different i? No, outer loop is i.
    # We compute one x[i] per outer iteration.
    # So inner loop accumulates scalar (or 1 lane).
    # Using vector for inner loop j step 4: we get 4 products. Need horizontal sum.
    # Better: Accumulate in 4 separate registers? No, just one sum.
    # Use scalar accumulator %xmm0. Vectorize loads/stores for y and A.
    # Load y[j:j+3] -> ymm1.
    # Gather A[j][i] -> ymm2.
    # vmulpd ymm1, ymm2 -> ymm3.
    # Horizontal add ymm3 -> scalar, add to %xmm0.
    # Horizontal add in AVX2: vhaddpd (in-lane), vperm2f128, vaddpd.
    # Or extract lanes. vmovmskpd? No.
    # vhaddpd %ymm3, %ymm3, %ymm3 -> [a+b, c+d, e+f, g+h]
    # vperm2f128 $1, %ymm3, %ymm3, %ymm4 -> swap 128-bit lanes
    # vaddpd %ymm4, %ymm3, %ymm3 -> [a+b+e+f, c+d+g+h, ...]
    # vhaddpd %ymm3, %ymm3, %ymm3 -> [sum, sum, ...]
    # vmovsd %xmm3, %xmm4; addsd %xmm4, %xmm0.
    # This is heavy overhead per 4 elements.
    # Given complexity, and that Phase 2/3 are memory bound (strided access), maybe scalar is acceptable?
    # Requirement: "You may use SSE2, AVX and AVX2 instructions." Not mandatory to vectorize everything.
    # But Phase 1 is major compute (n^3 vs n^2). Phase 2/3 are n^2.
    # I will implement Phase 2/3 with scalar loops for simplicity and correctness, vectorizing only Phase 1 and Phase 4 (w += alpha * A * x) which is row-major access (GEMV).
    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]. Row access! Vectorizable easily.

    # Decision: Phase 2 and 3 Scalar. Phase 1 and 4 Vectorized.

    # Phase 2 Scalar:
    # x[i] += beta * sum_j A[j*n + i] * y[j]
    # Phase 3 Scalar: x[i] += z[i]
    # Phase 4 Vectorized: w[i] += alpha * sum_j A[i*n + j] * x[j]

    # Let's do Phase 2 & 3 combined scalar loop over i.
    xorl %eax, %eax          # i = 0
.L_p23_outer:
    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0
    xorl %ecx, %ecx              # j = 0
.L_p23_inner:
    # A[j*n + i]
    movq %rax, %rdx
    imulq %rbx, %rdx             # rdx = j * n
    addq %rcx, %rdx              # rdx = j*n + i? Wait. i is %rax. j is %rcx.
    # Index = j * n + i.
    movq %rcx, %rdx
    imulq %rbx, %rdx             # rdx = j * n
    addq %rax, %rdx              # rdx = j*n + i
    vmovsd (%r12,%rdx,8), %xmm1  # A[j][i]
    vmovsd (%r15,%rcx,8), %xmm2  # y[j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    cmpq %rbx, %rcx
    jb .L_p23_inner

    # sum in xmm0. Multiply beta, add to x[i], add z[i]
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd (%r11,%rax,8), %xmm1  # x[i]
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdi,%rax,8), %xmm0  # z[i]
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rax,8)  # x[i] = ...

    incq %rax
    cmpq %rbx, %rax
    jb .L_p23_outer

    # ============================================================
    # Phase 4: w += alpha * A * x
    # w[i] += alpha * sum_j A[i][j] * x[j]
    # Row major access on A and x. Vectorize inner j by 4.
    # Outer loop i.
    # ============================================================
    vbroadcastsd %xmm13, %ymm13     # ymm13 = alpha
    xorl %eax, %eax                 # i = 0
.L_p4_outer:
    # Row base
    movq %rax, %rcx
    imulq %rbx, %rcx                # rcx = i * n
    leaq (%r12,%rcx,8), %rsi        # rsi = RowBase = A + i*n*8

    vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = vector accumulator (4 lanes)
    xorl %ecx, %ecx                 # j = 0
.L_p4_inner_vec:
    # Load A[i][j:j+3], x[j:j+3]
    vmovupd (%rsi,%rcx,8), %ymm1    # A row segment
    vmovupd (%r11,%rcx,8), %ymm2    # x segment

    # FMA: acc += A * x
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq $4, %rcx
    cmpq %rbx, %rcx
    jb .L_p4_inner_vec

    # Horizontal sum of ymm0
    vhaddpd %ymm0, %ymm0, %ymm0     # [a+b, c+d, a+b, c+d] (in-lane)
    vperm2f128 $1, %ymm0, %ymm0, %ymm1 # swap lanes
    vaddpd %ymm1, %ymm0, %ymm0      # [a+b+c+d, ...]
    vhaddpd %ymm0, %ymm0, %ymm0     # [sum, sum, ...]
    vmovsd %xmm0, %xmm1             # scalar sum

    # Multiply alpha
    vmulsd %xmm13, %xmm1, %xmm1

    # Add to w[i]
    vmovsd (%r10,%rax,8), %xmm0     # w[i]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax,8)     # w[i]

    # Remainder loop for j
    movq %rcx, %rdx
.L_p4_inner_rem:
    cmpq %rbx, %rdx
    jge .L_p4_outer_next
    vmovsd (%rsi,%rdx,8), %xmm1
    vmovsd (%r11,%rdx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0      # accumulate in xmm0 (scalar)
    incq %rdx
    jmp .L_p4_inner_rem

.L_p4_outer_next:
    incq %rax
    cmpq %rbx, %rax
    jb .L_p4_outer

.L_epilogue:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver
