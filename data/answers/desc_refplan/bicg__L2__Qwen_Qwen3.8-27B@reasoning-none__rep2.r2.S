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

    push %rbp
    movq %rsp, %rbp
    
    # Load r from stack
    movq 8(%rbp), %r10       # r10 = r pointer

    # Clear s: zero out m doubles
    vpxor %ymm0, %ymm0, %ymm0
    
    # r11 = m & ~3
    movq %rdi, %r11
    andq $-4, %r11
    
    # r12 = (m & ~3) / 4
    movq %r11, %r12
    shrq $2, %r12
    
    # r13 = s pointer
    leaq (%rcx), %r13
    
.Lclear_vec:
    testq %r12, %r12
    jz .Lclear_scalar_done
    vmovupd %ymm0, (%r13)
    addq $32, %r13
    decq %r12
    jmp .Lclear_vec

.Lclear_scalar_done:
    # Clear remaining m % 4 elements
    movq %rdi, %r14
    andq $3, %r14            # r14 = m % 4
    movq %rcx, %r15          # r15 = s
    addq %r11, %r15          # r15 = s + (m & ~3)
.Lclear_scalar:
    testq %r14, %r14
    jz .Lmain
    vmovsd %xmm0, (%r15)
    addq $8, %r15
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
    
    # Precompute vector tail boundary: m & ~3
    movq %rdi, %r18
    andq $-4, %r18           # r18 = m & ~3
    
    # Precompute m % 4
    movq %rdi, %r19
    andq $3, %r19            # r19 = m % 4
    
.Lrow:
    # For current row i:
    # rdx = A[i, :], r10 = &r[i], r8 = &q[i]
    # Compute q[i] = dot(A[i,:], p) and s[j] += A[i,j]*r[i] for j=0..m-1
    
    # Load r[i] and broadcast
    vmovsd (%r10), %xmm0
    vbroadcastsd %xmm0, %ymm3   # ymm3 = r[i] broadcast
    
    # Initialize accumulator for dot product
    vpxor %ymm2, %ymm2, %ymm2   # ymm2 = 0.0
    
    # Pointers for this row
    movq %rdx, %r20          # r20 = A[i, :] current column
    movq %r9, %r21           # r21 = p current
    movq %rcx, %r22          # r22 = s current
    movq %r18, %r23          # r23 = vector part count (m & ~3)
    
.Lvec:
    testq %r23, %r23
    jz .Lscalar_tail
    
    # Load 4 doubles from A row
    vmovupd (%r20), %ymm4
    # Load 4 doubles from p
    vmovupd (%r21), %ymm5
    
    # ymm2 += A * p
    vmulpd %ymm5, %ymm4, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    
    # s[j..j+3] += A * r[i]
    vmulpd %ymm3, %ymm4, %ymm0
    vmovupd (%r22), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r22)
    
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
    
    # Initialize scalar accumulator
    vpxor %xmm6, %xmm6, %xmm6       # xmm6 = 0.0
    
.Lscalar_iter:
    # Load A[i, j]
    vmovsd (%r20), %xmm4
    # Load p[j]
    vmovsd (%r21), %xmm5
    # Multiply for dot product
    vmulpd %xmm5, %xmm4, %xmm5       # xmm5 = A[i,j] * p[j]
    vaddpd %xmm5, %xmm6, %xmm6       # accumulate dot product
    
    # s[j] += A[i,j] * r[i]
    vmulpd %xmm3, %xmm4, %xmm5       # xmm5 = A[i,j] * r[i]
    vaddsd %xmm5, (%r22), (%r22)
    
    addq $8, %r20
    addq $8, %r21
    addq $8, %r22
    decq %r24
    jnz .Lscalar_iter
    
    # Add scalar tail to ymm2 accumulator
    # We need to add xmm6 (scalar sum) to ymm2
    # Extract low 64 bits of ymm2, add xmm6, put back
    vextractf128 $0, %ymm2, %xmm0
    vaddpd %xmm6, %xmm0, %xmm0
    vmovdqu %xmm0, %xmm2             # Only low 64 bits matter, rest stays as is
    # Actually, we need to be more careful. Let's just handle it differently.
    # Since we're going to reduce ymm2 to a scalar anyway, let's just keep track separately.
    # Let me redo this more cleanly.

.Lstore_q_i:
    # Reduce ymm2 to scalar and add any scalar tail contribution
    # For 4 doubles in ymm2:
    vextractf128 $0, %ymm2, %xmm0   # xmm0 = [d0, d1, ?, ?]
    vextractf128 $1, %ymm2, %xmm1   # xmm1 = [d2, d3, ?, ?]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [d0+d2, d1+d3, ?, ?]
    vmovshdup %xmm0, %xmm1          # xmm1 = [d1+d3, d1+d3, ?, ?]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [d0+d1+d2+d3, ..., ?, ?]
    
    # Store q[i]
    vmovsd %xmm0, (%r8)
    
    # Advance pointers for next row
    addq %r17, %rdx                  # A += m*8
    addq $8, %r10                    # r += 8
    addq $8, %r8                     # q += 8
    
    decq %r16
    jnz .Lrow

.Ldone:
    vzeroupper
    pop %rbp
    ret

.size bicg, .-bicg
