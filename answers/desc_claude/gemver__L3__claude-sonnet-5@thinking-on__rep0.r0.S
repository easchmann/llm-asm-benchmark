.text
.globl gemver
.type gemver,@function
gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # n
    mov %rsi, %r13      # A
    mov %rdx, %r14      # u1
    mov %rcx, %r15      # v1
    mov %r8,  %rbx      # u2
    mov %r9,  %rbp      # v2

    mov 56(%rsp), %r8    # w  (7th integer arg)
    mov 64(%rsp), %r9    # x
    mov 72(%rsp), %r10   # y
    mov 80(%rsp), %r11   # z

    vmovapd %xmm0, %xmm14   # alpha
    vmovapd %xmm1, %xmm15   # beta

    # ---------- Phase 1: A += outer(u1,v1) + outer(u2,v2) ----------
    xor %rax, %rax            # i = 0
.L1_outer:
    cmp %r12, %rax
    jge .L1_outer_done

    movsd (%r14,%rax,8), %xmm2    # u1[i]
    movsd (%rbx,%rax,8), %xmm3    # u2[i]
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    mov %rax, %rdx
    imul %r12, %rdx
    lea (%r13,%rdx,8), %rsi       # rowptr = &A[i*n]

    xor %rcx, %rcx                # j = 0
.L1_vec:
    lea 4(%rcx), %rdx
    cmp %r12, %rdx
    jg .L1_tail
    vmovupd (%r15,%rcx,8), %ymm4   # v1[j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm5   # v2[j..j+3]
    vmulpd %ymm2, %ymm4, %ymm6
    vmulpd %ymm3, %ymm5, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd (%rsi,%rcx,8), %ymm8
    vaddpd %ymm6, %ymm8, %ymm8
    vmovupd %ymm8, (%rsi,%rcx,8)
    add $4, %rcx
    jmp .L1_vec
.L1_tail:
    cmp %r12, %rcx
    jge .L1_inner_done
    movsd (%r15,%rcx,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%rbp,%rcx,8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd (%rsi,%rcx,8), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rsi,%rcx,8)
    inc %rcx
    jmp .L1_tail
.L1_inner_done:
    inc %rax
    jmp .L1_outer
.L1_outer_done:

    # ---------- Phase 2a: x += z ----------
    xor %rax, %rax
.L2a_vec:
    lea 4(%rax), %rdx
    cmp %r12, %rdx
    jg .L2a_tail
    vmovupd (%r9,%rax,8), %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    add $4, %rax
    jmp .L2a_vec
.L2a_tail:
    cmp %r12, %rax
    jge .L2a_done
    movsd (%r9,%rax,8), %xmm0
    movsd (%r11,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    inc %rax
    jmp .L2a_tail
.L2a_done:

    # ---------- Phase 2b: x += beta * A^T * y ----------
    xor %rax, %rax             # j = 0
.L2b_outer:
    cmp %r12, %rax
    jge .L2b_done

    movsd (%r10,%rax,8), %xmm0   # y[j]
    mulsd %xmm15, %xmm0          # beta * y[j]
    vbroadcastsd %xmm0, %ymm0

    mov %rax, %rdx
    imul %r12, %rdx
    lea (%r13,%rdx,8), %rsi       # rowptr = &A[j*n]

    xor %rcx, %rcx
.L2b_inner_vec:
    lea 4(%rcx), %rdi
    cmp %r12, %rdi
    jg .L2b_inner_tail
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vmovupd (%r9,%rcx,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r9,%rcx,8)
    add $4, %rcx
    jmp .L2b_inner_vec
.L2b_inner_tail:
    cmp %r12, %rcx
    jge .L2b_inner_done
    movsd (%rsi,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd (%r9,%rcx,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r9,%rcx,8)
    inc %rcx
    jmp .L2b_inner_tail
.L2b_inner_done:
    inc %rax
    jmp .L2b_outer
.L2b_done:

    # ---------- Phase 3: w += alpha * A * x ----------
    xor %rax, %rax             # i = 0
.L3_outer:
    cmp %r12, %rax
    jge .L3_done

    mov %rax, %rdx
    imul %r12, %rdx
    lea (%r13,%rdx,8), %rsi       # rowptr = &A[i*n]

    vxorpd %ymm4, %ymm4, %ymm4
    xor %rcx, %rcx
.L3_inner_vec:
    lea 4(%rcx), %rdi
    cmp %r12, %rdi
    jg .L3_inner_tail
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%r9,%rcx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    add $4, %rcx
    jmp .L3_inner_vec
.L3_inner_tail:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
.L3_tail_loop:
    cmp %r12, %rcx
    jge .L3_inner_done
    movsd (%rsi,%rcx,8), %xmm2
    movsd (%r9,%rcx,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm4
    inc %rcx
    jmp .L3_tail_loop
.L3_inner_done:
    mulsd %xmm14, %xmm4
    movsd (%r8,%rax,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r8,%rax,8)
    inc %rax
    jmp .L3_outer
.L3_done:

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size gemver, .-gemver
