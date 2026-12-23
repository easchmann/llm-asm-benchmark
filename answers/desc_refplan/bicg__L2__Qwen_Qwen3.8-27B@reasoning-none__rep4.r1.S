.text
.globl bicg
.type bicg, @function
bicg:
    # Arguments (System V AMD64):
    # rdi = m
    # rsi = n
    # rdx = A (n x m, row-major)
    # rcx = s (length m)
    # r8  = q (length n)
    # r9  = p (length m)
    # [rsp+8] = r (length n)

    # Save r10 (callee-saved)
    push    r10
    mov     r10, [rsp+8]        # r10 = r

    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r

    # First, zero out s (m elements)
    # Vector part: store 4 doubles at a time
    mov     rax, rdi            # rax = m
    and     rax, -4             # rax = m & ~3
    mov     r12, rcx            # r12 = s pointer
    vpxor   ymm0, ymm0, ymm0
    xor     r13, r13            # index
.clear_s_vec:
    test    rax, rax
    jle     .clear_s_tail
    vmovups YMMWORD PTR [r12+r13*8], ymm0
    add     r13, 4
    sub     rax, 4
    jmp     .clear_s_vec
.clear_s_tail:
    # Scalar tail: elements from (m & ~3) to m-1
    mov     rax, rdi            # rax = m
    and     rax, 3              # rax = m % 4
    # r13 already points to start of tail
    xorpd   xmm0, xmm0
.clear_s_tail_loop:
    test    rax, rax
    jle     .main_loop
    movsd   QWORD PTR [r12+r13*8], xmm0
    inc     r13
    dec     rax
    jmp     .clear_s_tail_loop

.main_loop:
    # Main loop over rows
    mov     rax, rsi            # rax = n (row counter)
    test    rax, rax
    jle     .done

    mov     r11, rdi            # r11 = m
    and     r11, -4             # r11 = m & ~3

.row_loop:
    # rdx = current row start (A + i*m)
    # r10 = r + i
    # r8 = q + i

    # Broadcast r[i] into ymm3
    movsd   xmm0, QWORD PTR [r10]
    vbroadcastsd ymm3, xmm0

    # Zero dot product accumulator
    vpxor   ymm2, ymm2, ymm2

    # Vector part: j = 0 to r11-1, step 4
    xor     r13, r13
.vec_loop:
    cmp     r13, r11
    jge     .scalar_part
    # Load A[i][j..j+3]
    vmovups ymm4, YMMWORD PTR [rdx+r13*8]
    # Load p[j..j+3]
    vmovups ymm5, YMMWORD PTR [r9+r13*8]
    # ymm2 += A * p
    vmulps  ymm6, ymm4, ymm5
    vaddps  ymm2, ymm2, ymm6
    # s[j..j+3] += A * r[i]
    vmulps  ymm6, ymm4, ymm3
    vmovups ymm7, YMMWORD PTR [r12+r13*8]
    vaddps  ymm7, ymm7, ymm6
    vmovups YMMWORD PTR [r12+r13*8], ymm7
    add     r13, 4
    jmp     .vec_loop

.scalar_part:
    # Scalar part: j = r11 to m-1
    mov     r13, r11
    xorpd   xmm1, xmm1          # scalar dot product accumulator
.scalar_loop:
    cmp     r13, rdi
    jge     .reduce_dot
    # Load A[i][j]
    movsd   xmm0, QWORD PTR [rdx+r13*8]
    # Load p[j]
    movsd   xmm2, QWORD PTR [r9+r13*8]
    # Accumulate dot product: xmm1 += A[i][j] * p[j]
    vmulpd  xmm2, xmm2, xmm0
    vaddpd  xmm1, xmm1, xmm2
    # s[j] += A[i][j] * r[i]
    movsd   xmm3, QWORD PTR [r10]
    vmulpd  xmm0, xmm0, xmm3
    movsd   xmm4, QWORD PTR [r12+r13*8]
    vaddpd  xmm4, xmm4, xmm0
    movsd   QWORD PTR [r12+r13*8], xmm4
    inc     r13
    jmp     .scalar_loop

.reduce_dot:
    # Reduce ymm2 to scalar
    vextractf128 xmm0, ymm2, 0
    vextractf128 xmm5, ymm2, 1
    vaddpd   xmm5, xmm5, xmm0
    vpermilpd xmm0, xmm5, 1
    vaddpd   xmm5, xmm5, xmm0
    # xmm5 low double = vector sum
    vaddpd   xmm1, xmm1, xmm5
    # Store to q[i]
    movsd    QWORD PTR [r8], xmm1

    # Advance pointers
    lea     rdx, [rdx+rdi*8]    # A += m * 8
    add     r10, 8               # r += 1
    add     r8, 8                # q += 1
    dec     rax
    jne     .row_loop

.done:
    vzeroupper
    pop     r10
    ret
.size bicg, .-bicg

.section .note.GNU-stack,"",@progbits
