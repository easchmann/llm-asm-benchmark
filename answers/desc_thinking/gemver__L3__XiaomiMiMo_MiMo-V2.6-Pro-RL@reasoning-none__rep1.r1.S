.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV ABI:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   stack+8(w) +8(x) +8(y) +8(z)

gemver:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15

    # Spill scalar args we need to keep
    sub   rsp, 64
    movsd  QWORD PTR [rsp+0],  xmm0        # alpha
    movsd  QWORD PTR [rsp+8],  xmm1        # beta

    # Register-set: save everything we need up-front
    mov   r12, rdi          # r12 = n
    mov   r13, rsi          # r13 = A
    mov   r14, rdx          # r14 = u1
    mov   r15, rcx          # r15 = v1
    # r8  = u2, r9 = v2 (still live)

    # ============================================================
    # Part 1:  A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xor   r11, r11                          # r11 = i = 0
..L_rowsA:
    cmp   r11, r12
    jge   ..L_doneA

    # Load u1[i], u2[i] and broadcast
    vmovsd     xmm8,  [r14 + r11*8]
    vmovsd     xmm9,  [r8  + r11*8]
    vbroadcastsd ymm8, xmm8               # u1[i]
    vbroadcastsd ymm9, xmm9               # u2[i]

    # row_ptr = A + i*n*8
    mov   rax, r12
    imul  rax, r11
    lea   rbx, [r13 + rax*8]

    # vector loop over cols, 4 at a time
    mov   rax, r12
    and   rax, -4                          # n & ~3  (may be 0)

    xor   rcx, rcx                         # rcx = j
    test  rax, rax
    jz    ..L_tailA

..L_vecA:
    cmp   rcx, rax
    jge   ..L_tailA

    vmovupd  ymm0, [rbx + rcx*8]          # A[i,j..j+3]
    vmovupd  ymm1, [r15 + rcx*8]          # v1[j..j+3]
    vmovupd  ymm2, [r9  + rcx*8]          # v2[j..j+3]

    vfmadd231pd ymm0, ymm8, ymm1          # A += u1[i]*v1
    vfmadd231pd ymm0, ymm9, ymm2          # A += u2[i]*v2

    vmovupd  [rbx + rcx*8], ymm0

    add   rcx, 4
    jmp   ..L_vecA

..L_tailA:
    cmp   rcx, r12
    jge   ..L_rowAdone

    vmovsd   xmm0, [rbx + rcx*8]
    vmovsd   xmm1, [r15 + rcx*8]
    vmovsd   xmm2, [r9  + rcx*8]

    vfmadd231sd xmm0, xmm1, [r14 + r11*8]   # A += u1[i]*v1[j]
    vfmadd231sd xmm0, xmm2, [r8  + r11*8]   # A += u2[i]*v2[j]

    vmovsd   [rbx + rcx*8], xmm0
    inc   rcx
    jmp   ..L_tailA

..L_rowAdone:
    inc   r11
    jmp   ..L_rowsA

..L_doneA:
    vzeroupper

    # ============================================================
    # Part 2:  x[i] += beta * sum_k(A[k,i] * y[k]) + z[i]
    #      ie x = x + z + beta * A^T * y
    # Reformulate: x += z  (loop A over rows):  x[i] += beta*y[k]*A[k,i]
    # ============================================================

    # Reload pointers
    mov   rsi, [rbp+16]      # w
    mov   rbx, [rbp+24]      # x
    mov   rcx, [rbp+32]      # y
    mov   r15, [rbp+40]      # z  (v1 no longer needed)
    # A = r13, n = r12

    # --- x += z ---
    mov   rax, r12
    and   rax, -4
    xor   rdx, rdx
    test  rax, rax
    jz    ..L_xzTail

..L_xzVec:
    cmp   rdx, rax
    jge   ..L_xzTail
    vmovupd  ymm0, [rbx + rdx*8]
    vmovupd  ymm1, [r15 + rdx*8]
    vaddpd   ymm0, ymm0, ymm1
    vmovupd  [rbx + rdx*8], ymm0
    add   rdx, 4
    jmp   ..L_xzVec

..L_xzTail:
    cmp   rdx, r12
    jge   ..L_xzDone
    vmovsd   xmm0, [rbx + rdx*8]
    vaddsd   xmm0, xmm0, [r15 + rdx*8]
    vmovsd   [rbx + rdx*8], xmm0
    inc   rdx
    jmp   ..L_xzTail

..L_xzDone:
    # --- accumulate beta * A^T * y over rows of A ---
    # Load beta from stack
    vmovsd  xmm10, [rsp+8]           # xmm10 = beta

    xor   r11, r11                   # k = 0 (row of A)
..L_AyRows:
    cmp   r11, r12
    jge   ..L_AyDone

    # coeff = beta * y[k]
    vmovsd      xmm0, [rcx + r11*8]
    vmulsd      xmm0, xmm0, xmm10
    vbroadcastsd ymm0, xmm0

    # row_ptr = A + k*n*8
    mov   rax, r12
    imul  rax, r11
    lea   r9, [r13 + rax*8]

    mov   rax, r12
    and   rax, -4
    xor   rdx, rdx
    test  rax, rax
    jz    ..L_AyTail

..L_AyVec:
    cmp   rdx, rax
    jge   ..L_AyTail
    vmovupd  ymm1, [r9  + rdx*8]
    vmovupd  ymm2, [rbx + rdx*8]
    vfmadd231pd ymm2, ymm1, ymm0
    vmovupd  [rbx + rdx*8], ymm2
    add   rdx, 4
    jmp   ..L_AyVec

..L_AyTail:
    cmp   rdx, r12
    jge   ..L_AyRow
    vmovsd   xmm1, [r9  + rdx*8]
    vmovsd   xmm2, [rbx + rdx*8]
    vfmadd231sd xmm2, xmm1, xmm0
    vmovsd   [rbx + rdx*8], xmm2
    inc   rdx
    jmp   ..L_AyTail

..L_AyRow:
    inc   r11
    jmp   ..L_AyRows

..L_AyDone:
    vzeroupper

    # ============================================================
    # Part 3:  w[i] += alpha * sum_j(A[i,j] * x[j])
    #   = w + alpha * A * x
    # ============================================================

    vmovsd  xmm10, [rsp+0]           # xmm10 = alpha
    # w=rsi, x=rbx, A=r13, n=r12

    xor   r11, r11                   # i = 0
..L_wRows:
    cmp   r11, r12
    jge   ..L_endW

    # row_ptr = A + i*n*8
    mov   rax, r12
    imul  rax, r11
    lea   r9, [r13 + rax*8]

    # Vectorized dot product
    vxorpd  ymm1, ymm1, ymm1         # ymm1 = 0

    mov   rax, r12
    and   rax, -4
    xor   rdx, rdx
    test  rax, rax
    jz    ..L_wTail

..L_wVec:
    cmp   rdx, rax
    jge   ..L_wTail
    vmovupd  ymm0, [r9  + rdx*8]
    vmovupd  ymm2, [rbx + rdx*8]
    vmulpd   ymm0, ymm0, ymm2
    vaddpd   ymm1, ymm1, ymm0
    add   rdx, 4
    jmp   ..L_wVec

..L_wTail:
    cmp   rdx, r12
    jge   ..L_wReduce
    vmovsd   xmm3, [r9  + rdx*8]
    vmovsd   xmm4, [rbx + rdx*8]
    vmulsd   xmm3, xmm3, xmm4
    vaddsd   xmm1, xmm1, xmm3
    inc   rdx
    jmp   ..L_wTail

..L_wReduce:
    # horizontal sum of ymm1
    vextractf128 xmm2, ymm1, 1
    vaddpd       xmm1, xmm1, xmm2   # xmm1 = [a+b, c+d, -, -]
    vunpckhpd    xmm2, xmm1, xmm1   # hmm simpler: vhaddpd
    vhaddpd      xmm1, xmm1, xmm1   # xmm1[0] = sum

    # alpha * sum
    vmulsd   xmm1, xmm1, xmm10

    vmovsd   xmm4, [rsi + r11*8]
    vaddsd   xmm4, xmm4, xmm1
    vmovsd   [rsi + r11*8], xmm4

    inc   r11
    jmp   ..L_wRows

..L_endW:
    vzeroupper

    # Restore
    add   rsp, 64
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

.size gemver, .-gemver
