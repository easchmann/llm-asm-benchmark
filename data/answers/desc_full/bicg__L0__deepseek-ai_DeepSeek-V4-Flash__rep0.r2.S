    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack+8 = r

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp               # keep stack 16-byte aligned after 6 pushes

    mov %rdi, %r13             # m
    mov %rsi, %r14             # n
    mov %rdx, %r15             # A
    mov %rcx, %rbx             # s
    mov %r8,  %r12             # q
    mov %r9,  %rcx             # p
    mov 16(%rbp), %r11         # r

    # --- Zero s[0..m-1] ---
    xor %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
.Linit_s_vec:
    cmp %r13, %rax
    jge .Linit_s_scalar
    vmovupd %ymm0, (%rbx,%rax,8)
    add $4, %rax
    jmp .Linit_s_vec
.Linit_s_scalar:
    cmp %r13, %rax
    jge .Linit_s_done
    movsd %xmm0, (%rbx,%rax,8)
    inc %rax
    jmp .Linit_s_scalar
.Linit_s_done:

    # --- Outer loop over i = 0..n-1 ---
    xor %r10, %r10             # i
.Louter:
    cmp %r14, %r10
    jge .Ldone

    # q[i] = 0.0
    vxorpd %xmm2, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%r10,8)

    # Load r[i]
    movsd (%r11,%r10,8), %xmm3

    # Row pointer = A + i*m
    mov %r10, %rax
    imul %r13, %rax
    lea (%r15,%rax,8), %rsi

    # Vector loop over j in blocks of 4
    xor %r8d, %r8d            # j (vector index)
    vxorpd %ymm4, %ymm4, %ymm4   # q accumulator

.Linner_vec:
    mov %r8d, %eax
    shl $2, %eax              # j*4
    lea 4(%rax), %edx
    cmp %r13, %rdx            # check j*4+4 <= m
    jg .Linner_scalar_pre

    # load A row, p, s
    vmovupd (%rsi,%rax,8), %ymm5
    vmovupd (%rcx,%rax,8), %ymm6
    vmovupd (%rbx,%rax,8), %ymm8

    # q += A * p
    vfmadd231pd %ymm5, %ymm6, %ymm4

    # s += r[i] * A
    vbroadcastsd %xmm3, %ymm7
    vfmadd231pd %ymm7, %ymm5, %ymm8
    vmovupd %ymm8, (%rbx,%rax,8)

    add $4, %r8d
    jmp .Linner_vec

.Linner_scalar_pre:
    mov %r8d, %eax
    shl $2, %eax              # current j

.Linner_scalar:
    cmp %r13, %rax
    jge .Linner_done

    # load A[i][j], p[j]
    movsd (%rsi,%rax,8), %xmm5
    movsd (%rcx,%rax,8), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    vmovsd %xmm4, (%r12,%r10,8)   # update q[i] (partial)

    # s[j] += r[i] * A[i][j]
    movsd (%rsi,%rax,8), %xmm5
    mulsd %xmm3, %xmm5
    movsd (%rbx,%rax,8), %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%rbx,%rax,8)

    inc %rax
    jmp .Linner_scalar

.Linner_done:
    # Reduce q accumulator (4 doubles) into scalar
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd %xmm4, (%r12,%r10,8)

    inc %r10
    jmp .Louter

.Ldone:
    vzeroupper
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size bicg, .-bicg
