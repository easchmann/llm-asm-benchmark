    .text
    .globl bicg
    .type bicg, @function

bicg:
    # 7th argument r is at 8(%rsp) on entry
    mov 8(%rsp), %r11

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx          # m
    mov %rsi, %rbp          # n
    mov %rdx, %r12          # A
    mov %rcx, %r13          # s
    mov %r8,  %r14          # q
    mov %r9,  %r9           # p stays in r9
    mov %r11, %r15          # r

    # Zero all elements of s
    vxorpd %ymm0, %ymm0, %ymm0
    xor %ecx, %ecx
    mov %rbx, %rdx
    sub $4, %rdx
    cmp %rdx, %rcx
    jg .Lzero_tail

.Lzero_vec:
    vmovupd %ymm0, (%r13,%rcx,8)
    add $4, %rcx
    cmp %rdx, %rcx
    jle .Lzero_vec

.Lzero_tail:
    cmp %rbx, %rcx
    jge .Lzero_done
    vmovsd %xmm0, (%r13,%rcx,8)
    inc %rcx
    jmp .Lzero_tail

.Lzero_done:

    xor %r8d, %r8d          # i = 0
    mov %r12, %rdi          # row pointer = A
    lea (,%rbx,8), %r10     # row stride in bytes = m * 8

.Lrow_loop:
    cmp %rbp, %r8
    jge .Ldone

    # dot product accumulator vector
    vxorpd %ymm1, %ymm1, %ymm1
    # scalar tail accumulator
    vxorpd %xmm6, %xmm6, %xmm6
    vbroadcastsd (%r15,%r8,8), %ymm5   # r[i] broadcast

    xor %ecx, %ecx          # j = 0
    mov %rbx, %rdx
    sub $4, %rdx
    cmp %rdx, %rcx
    jg .Ltail_loop

.Lvec_loop:
    vmovupd (%rdi,%rcx,8), %ymm2       # A[i][j..j+3]
    vmovupd (%r9,%rcx,8), %ymm3        # p[j..j+3]

    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1         # q dot accumulate

    vmulpd %ymm2, %ymm5, %ymm4         # r[i] * A chunk
    vmovupd (%r13,%rcx,8), %ymm7
    vaddpd %ymm4, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rcx,8)       # update s

    add $4, %rcx
    cmp %rdx, %rcx
    jle .Lvec_loop

.Ltail_loop:
    cmp %rbx, %rcx
    jge .Ldot_done

    vmovsd (%rdi,%rcx,8), %xmm2        # A scalar
    vmovsd (%r9,%rcx,8), %xmm3         # p scalar

    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm4, %xmm6, %xmm6         # q tail accumulate

    vmulsd %xmm2, %xmm5, %xmm4         # r[i] * A
    vmovsd (%r13,%rcx,8), %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vmovsd %xmm7, (%r13,%rcx,8)        # update s

    inc %rcx
    jmp .Ltail_loop

.Ldot_done:
    # Horizontal sum of 4-lane ymm1 vector, plus scalar tail
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm1, %xmm2, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vaddsd %xmm6, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%r8,8)         # q[i] = result

    inc %r8
    add %r10, %rdi
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
