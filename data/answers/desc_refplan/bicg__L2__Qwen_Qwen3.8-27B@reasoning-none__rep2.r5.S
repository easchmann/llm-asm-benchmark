    .text
    .globl bicg
    .type bicg, @function

bicg:
    # System V calling convention:
    # rdi = m
    # rsi = n
    # rdx = A (n x m, row-major)
    # rcx = s (output, length m)
    # r8  = q (output, length n)
    # r9  = p (length m)
    # [rsp+8] = r (length n)

    # Load r from stack (7th argument)
    movq 8(%rsp), %r10       # r10 = r pointer

    # Clear s: zero out m doubles
    # r11 = m & ~3 (vector part length in elements)
    movq %rdi, %r11
    andq $-4, %r11           # r11 = m & ~3

    # Vector part: clear r11/4 * 4 elements
    movq %rcx, %r13
    vpxor %xmm0, %xmm0, %xmm0
    movq %r11, %r12
    shrq $2, %r12            # r12 = number of 4-double blocks

.Lclear_vec:
    testq %r12, %r12
    jz .Lclear_scalar_start
    vmovupd %xmm0, (%r13)
    vmovupd %xmm0, 16(%r13)
    addq $32, %r13
    decq %r12
    jmp .Lclear_vec

.Lclear_scalar_start:
    # Scalar part: clear remaining m % 4 elements
    movq %rdi, %r14
    andq $3, %r14            # r14 = m % 4
    # r13 already points to s + (m & ~3)
.Lclear_scalar:
    testq %r14, %r14
    jz .Lmain
    vmovupd %xmm0, (%r13)
    addq $8, %r13
    decq %r14
    jmp .Lclear_scalar

.Lmain:
    # Main loop: for each row i of A
    # r10 = r pointer, r8 = q pointer, rdx = A pointer, rcx = s pointer, r9 = p pointer
    # rsi = n (row count)

    movq %rsi, %r16          # r16 = n (remaining rows)
    testq %r16, %r16
    jz .Ldone

    # Precompute m*8 for row advancement
    movq %rdi, %r17
    shlq $3, %r17            # r17 = m * 8

    # Precompute m & ~3 for vector boundary
    movq %rdi, %r18
    andq $-4, %r18           # r18 = m & ~3

    # Precompute m % 4
    movq %rdi, %r19
    andq $3, %r19            # r19 = m % 4

.Lrow:
    # For current row i:
    # rdx = A[i, :], r10 = &r[i], r8 = &q[i]
    # Compute q[i] = dot(A[i,:], p) and s[j] += A[i,j]*r[i] for j=0..m-1

    # Initialize scalar accumulator for dot product
    vpxor %xmm6, %xmm6, %xmm6       # xmm6 = 0.0

    # Pointers for this row
    movq %rdx, %r20          # r20 = A[i, :] current column
    movq %r9, %r21           # r21 = p current
    movq %rcx, %r22          # r22 = s current

    # Process in 4-wide vector chunks
    movq %r18, %r23          # r23 = vector part count (m & ~3)

.Lvec:
    testq %r23, %r23
    jz .Lscalar_tail

    # Load 4 doubles from A row
    vmovupd (%r20), %xmm4
    vmovupd 16(%r20), %xmm5

    # Load 4 doubles from p
    vmovupd (%r21), %xmm1
    vmovupd 16(%r21), %xmm0

    # Compute A * p for first two elements
    vmulpd %xmm1, %xmm4, %xmm4       # xmm4 = A[0..1] * p[0..1]
    vaddpd %xmm4, %xmm6, %xmm6       # accumulate

    # Compute A * p for last two elements
    vmulpd %xmm0, %xmm5, %xmm5       # xmm5 = A[2..3] * p[2..3]
    vaddpd %xmm5, %xmm6, %xmm6       # accumulate

    # Load r[i] and broadcast
    vmovsd (%r10), %xmm3

    # s[0..1] += A[0..1] * r[i]
    vmovupd (%r22), %xmm1
    vmulpd %xmm3, %xmm4, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vmovupd %xmm1, (%r22)

    # s[2..3] += A[2..3] * r[i]
    vmovupd 16(%r22), %xmm0
    vmulpd %xmm3, %xmm5, %xmm5
    vaddpd %xmm5, %xmm0, %xmm0
    vmovupd %xmm0, 16(%r22)

    # Advance pointers
    addq $32, %r20
    addq $32, %r21
    addq $32, %r22
    subq $4, %r23
    jmp .Lvec

.Lscalar_tail:
    # Handle remaining m % 4 elements
    movq %r19, %r24          # r24 = m % 4
    testq %r24, %r24
    jz .Lstore_q_i

.Lscalar_iter:
    # Load A[i, j]
    vmovsd (%r20), %xmm4
    # Load p[j]
    vmovsd (%r21), %xmm5
    # Multiply for dot product
    vmulpd %xmm5, %xmm4, %xmm5       # xmm5 = A[i,j] * p[j]
    vaddpd %xmm5, %xmm6, %xmm6       # accumulate dot product

    # s[j] += A[i,j] * r[i]
    vmovsd (%r20), %xmm4
    vmovsd (%r10), %xmm5
    vmulpd %xmm5, %xmm4, %xmm5       # xmm5 = A[i,j] * r[i]
    # Load current s[j], add, store back
    vmovsd (%r22), %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vmovsd %xmm1, (%r22)

    addq $8, %r20
    addq $8, %r21
    addq $8, %r22
    decq %r24
    jnz .Lscalar_iter

.Lstore_q_i:
    # Store q[i]
    vmovsd %xmm6, (%r8)

    # Advance pointers for next row
    addq %r17, %rdx                  # A += m*8
    addq $8, %r10                    # r += 8
    addq $8, %r8                     # q += 8

    decq %r16
    jnz .Lrow

.Ldone:
    vzeroupper
    ret

    .size bicg, .-bicg
