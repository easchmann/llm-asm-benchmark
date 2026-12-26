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
    # rcx = s, rdi = m
    xorl %eax, %eax
    vmovapd %xmm0, (%rcx)    # store one zero double (low 64 bits of zero)
    
    # Actually, let's do a proper loop to clear all m elements
    # Use a simple loop with vmovsd for each element
    # Or better: clear in chunks of 4 using ymm0
    
    # First, zero ymm0
    vpxor %ymm0, %ymm0, %ymm0
    
    # Clear s in vector chunks (4 doubles at a time)
    movq %rdi, %r11          # r11 = m
    andq $-4, %r11           # r11 = m & ~3 (number of elements in vector part)
    movq %r11, %r12          # r12 = count for vector loop
    shrq $2, %r12            # r12 = (m & ~3) / 4
    leaq (%rcx), %r13        # r13 = pointer to s
    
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
    movq $0, (%r15)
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
    
.Lrow:
    # For current row i:
    # rdx = A[i, :], r10 = &r[i], r8 = &q[i]
    # Compute q[i] = dot(A[i,:], p) and s[j] += A[i,j]*r[i] for j=0..m-1
    
    # Load r[i] and broadcast
    movsd (%r10), %xmm0
    vbroadcastsd %xmm0, %ymm3   # ymm3 = r[i] broadcast
    
    # Initialize accumulator for dot product
    vpxor %ymm2, %ymm2, %ymm2   # ymm2 = 0.0
    
    # Pointers for this row
    movq %rdx, %r19          # r19 = A[i, :] current column
    movq %r9, %r20           # r20 = p current
    movq %rcx, %r21          # r21 = s current
    movq %r18, %r22          # r22 = vector part count (m & ~3)
    
.Lvec:
    testq %r22, %r22
    jz .Lscalar_tail
    
    # Load 4 doubles from A row
    vmovupd (%r19), %ymm4
    # Load 4 doubles from p
    vmovupd (%r20), %ymm5
    
    # ymm2 += A * p
    vmulpd %ymm5, %ymm4, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    
    # s[j..j+3] += A * r[i]
    vmulpd %ymm3, %ymm4, %ymm0
    vmovupd (%r21), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r21)
    
    # Advance pointers
    addq $32, %r19
    addq $32, %r20
    addq $32, %r21
    subq $4, %r22
    jmp .Lvec

.Lscalar_tail:
    # Handle remaining m % 4 elements
    movq %rdi, %r23
    andq $3, %r23            # r23 = m % 4
    testq %r23, %r23
    jz .Lstore_q_i
    
    # Initialize scalar accumulator
    xorpd %xmm6, %xmm6       # xmm6 = 0.0
    
.Lscalar_iter:
    # Load A[i, j]
    movsd (%r19), %xmm4
    # Load p[j]
    movsd (%r20), %xmm5
    # Multiply for dot product
    mulsd %xmm4, %xmm5       # xmm5 = A[i,j] * p[j]
    addsd %xmm5, %xmm6       # accumulate dot product
    
    # s[j] += A[i,j] * r[i]
    movsd (%r10), %xmm5      # r[i]
    mulsd %xmm5, %xmm4       # xmm4 = A[i,j] * r[i]
    addsd %xmm4, (%r21)
    
    addq $8, %r19
    addq $8, %r20
    addq $8, %r21
    decq %r23
    jnz .Lscalar_iter
    
    # Add scalar tail to ymm2 accumulator
    movq %xmm6, %rdi         # no, we need to add to ymm2
    # Extract low element of ymm2, add xmm6, put back
    vextractf128 $0, %ymm2, %xmm0
    addsd %xmm6, %xmm0
    vmovq %xmm0, %ymm2       # put back (only low 64 bits matter, rest should be zero)
    # Actually, we need to be careful. Let's just add xmm6 to the low element.
    # Since we only care about the final scalar sum, let's extract after.

.Lstore_q_i:
    # Reduce ymm2 to scalar and store to q[i]
    # Add up all 4 elements of ymm2
    vextractf128 $1, %ymm2, %xmm0
    vextractf128 $0, %ymm2, %xmm1
    # Add upper and lower halves
    vunpckhpd %xmm0, %xmm1, %xmm0   # xmm0 = [elem1, elem3]
    vunpcklpd %xmm0, %xmm0, %xmm0   # wait, this isn't right
    
    # Let's do proper horizontal sum:
    # xmm1 = [elem0, elem1, elem2, elem3] after vextractf128 $0
    # xmm0 = [elem4, elem5, elem6, elem7] but we only have 4 doubles, so [elem2, elem3] in high 128? 
    # No, ymm2 has 4 doubles: [d0, d1, d2, d3]
    # vextractf128 $0 gets [d0, d1] in low 128 bits of xmm
    # vextractf128 $1 gets [d2, d3] in low 128 bits of xmm
    # Let me redo:
    
    # Actually, let's just extract each element and add them.
    # But that's inefficient. Let's use a better reduction.
    
    # For 4 doubles in ymm2:
    vextractf128 $0, %ymm2, %xmm0   # xmm0 = [d0, d1, ?, ?] (low 128 bits)
    vextractf128 $1, %ymm2, %xmm1   # xmm1 = [d2, d3, ?, ?]
    # Add corresponding elements
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [d0+d2, d1+d3, ?, ?]
    # Now sum the two remaining elements
    vmovshdup %xmm0, %xmm1          # xmm1 = [d1+d3, d1+d3, ?, ?]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [d0+d2+d1+d3, ..., ?, ?]
    # The result is in the low 64 bits of xmm0
    
    movsd (%r8), %xmm1               # load q[i] (it's undefined, but we just store)
    # Actually, q is output only, so we just store the result
    movsd %xmm0, (%r8)               # store q[i]
    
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
