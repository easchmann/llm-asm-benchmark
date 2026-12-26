    .text
    .globl mvt
    .type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %rbx      # n
    movq %rsi, %rbp      # x1
    movq %rdx, %r12      # x2
    movq %rcx, %r13      # y_1
    movq %r8,  %r14      # y_2
    movq %r9,  %r15      # A

    leaq (,%rbx,8), %r9  # r9 = n*8  (row stride in bytes)

    # ---------- First loop: x1[i] += sum_j A[i][j]*y_1[j] ----------
    xor %rax, %rax        # i = 0
    movq %r15, %rdx        # row pointer = A

.Lrow_loop:
    cmp %rbx, %rax
    jge .Lrow_done

    vxorpd %ymm1, %ymm1, %ymm1   # vector accumulator = 0
    xor %rcx, %rcx               # j = 0

.Ldot_vec_loop:
    leaq 4(%rcx), %r11
    cmp %rbx, %r11
    jg .Ldot_vec_done

    vmovupd (%rdx,%rcx,8), %ymm2
    vmovupd (%r13,%rcx,8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm1   # ymm1 += ymm2*ymm3

    addq $4, %rcx
    jmp .Ldot_vec_loop

.Ldot_vec_done:
    # horizontal sum of ymm1 (4 doubles) into xmm1[0]
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

.Ldot_scalar_loop:
    cmp %rbx, %rcx
    jge .Ldot_done
    movsd (%rdx,%rcx,8), %xmm2
    mulsd (%r13,%rcx,8), %xmm2
    addsd %xmm2, %xmm1
    incq %rcx
    jmp .Ldot_scalar_loop

.Ldot_done:
    movsd (%rbp,%rax,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rbp,%rax,8)

    addq %r9, %rdx        # advance to next row
    incq %rax
    jmp .Lrow_loop

.Lrow_done:

    # ---------- Second loop: x2[i] += sum_j A[j][i]*y_2[j] ----------
    movq %r15, %rdx        # row pointer = A
    xor %rax, %rax          # j = 0

.Lcol_loop:
    cmp %rbx, %rax
    jge .Lcol_done

    vbroadcastsd (%r14,%rax,8), %ymm0   # broadcast y_2[j]

    xor %rcx, %rcx           # i = 0

.Lcol_vec_loop:
    leaq 4(%rcx), %r11
    cmp %rbx, %r11
    jg .Lcol_vec_done

    vmovupd (%rdx,%rcx,8), %ymm2        # A[j][i..i+3]
    vmovupd (%r12,%rcx,8), %ymm3        # x2[i..i+3]
    vfmadd231pd %ymm2, %ymm0, %ymm3     # ymm3 += ymm0*ymm2
    vmovupd %ymm3, (%r12,%rcx,8)

    addq $4, %rcx
    jmp .Lcol_vec_loop

.Lcol_vec_done:
.Lcol_scalar_loop:
    cmp %rbx, %rcx
    jge .Lcol_scalar_done
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd (%r12,%rcx,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r12,%rcx,8)
    incq %rcx
    jmp .Lcol_scalar_loop

.Lcol_scalar_done:
    addq %r9, %rdx        # advance to next row
    incq %rax
    jmp .Lcol_loop

.Lcol_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size mvt, .-mvt
