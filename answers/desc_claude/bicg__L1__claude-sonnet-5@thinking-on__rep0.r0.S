.text
.globl bicg
.type bicg, @function
bicg:
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # 7th arg (r) is on the stack at 8(%rsp) at entry.
    mov 8(%rsp), %r10        # r10 = r pointer

    push %r12
    push %r13
    push %r14
    push %r15

    # ---- zero s[0..m-1] ----
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
    mov %rdi, %r11            # r11 = m
.Lzero4:
    lea 4(%rax), %r12
    cmp %r11, %r12
    jg .Lzero1
    vmovupd %ymm0, (%rcx,%rax,8)
    mov %r12, %rax
    jmp .Lzero4
.Lzero1:
    cmp %r11, %rax
    jge .Lzero_done
    vmovsd %xmm0, (%rcx,%rax,8)
    inc %rax
    jmp .Lzero1
.Lzero_done:

    # ---- main loop over rows ----
    xor %rax, %rax            # i = 0
    mov %rdx, %r13             # r13 = current row pointer (A + i*m)
.Lrow_loop:
    cmp %rsi, %rax
    jge .Ldone

    # q[i] = dot(row_i, p)
    vxorpd %ymm1, %ymm1, %ymm1
    xor %r14, %r14             # j = 0
    mov %rdi, %r15             # r15 = m
.Ldot4:
    lea 4(%r14), %r12
    cmp %r15, %r12
    jg .Ldot_fold
    vmovupd (%r13,%r14,8), %ymm2
    vmovupd (%r9,%r14,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    mov %r12, %r14
    jmp .Ldot4
.Ldot_fold:
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
.Ldot1:
    cmp %r15, %r14
    jge .Ldot_done
    vmovsd (%r13,%r14,8), %xmm2
    vmovsd (%r9,%r14,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    inc %r14
    jmp .Ldot1
.Ldot_done:
    vmovsd %xmm1, (%r8,%rax,8)

    # s[j] += r[i] * A[i][j]  for all j
    vbroadcastsd (%r10,%rax,8), %ymm6
    xor %r14, %r14
.Ls4:
    lea 4(%r14), %r12
    cmp %r15, %r12
    jg .Ls1
    vmovupd (%r13,%r14,8), %ymm2
    vmulpd %ymm6, %ymm2, %ymm2
    vmovupd (%rcx,%r14,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r14,8)
    mov %r12, %r14
    jmp .Ls4
.Ls1:
    cmp %r15, %r14
    jge .Ls_done
    vmovsd (%r13,%r14,8), %xmm2
    vmulsd %xmm6, %xmm2, %xmm2
    vmovsd (%rcx,%r14,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%r14,8)
    inc %r14
    jmp .Ls1
.Ls_done:

    lea (%r13,%rdi,8), %r13    # advance row pointer by m elements
    inc %rax
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
.size bicg, .-bicg
