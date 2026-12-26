.globl bicg
.text
bicg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # m
    mov %rsi, %r13        # n
    mov %rdx, %r14        # A (row pointer, advances each outer iteration)
    mov %rcx, %r15        # s
    mov %r8,  %rbx        # q (advances)
    mov %r9,  %rbp        # p (constant)
    mov 56(%rsp), %r10    # r pointer (7th arg, on stack; advances)

    # ---- zero s[0..m-1] ----
    vxorpd %xmm1, %xmm1, %xmm1
    xor %rdi, %rdi
    mov %r12, %rsi
    and $-4, %rsi
.zero_loop:
    cmp %rsi, %rdi
    jge .zero_tail
    vmovupd %ymm1, (%r15,%rdi,8)
    add $4, %rdi
    jmp .zero_loop
.zero_tail:
    cmp %r12, %rdi
    jge .zero_done
    vmovsd %xmm1, (%r15,%rdi,8)
    inc %rdi
    jmp .zero_tail
.zero_done:

    xor %r8, %r8          # i = 0 (loop counter; r8 free now, q moved to rbx)
.outer_loop:
    cmp %r13, %r8
    jge .outer_done

    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator for dot product
    vxorpd %xmm3, %xmm3, %xmm3   # scalar accumulator for tail of dot product

    vbroadcastsd (%r10), %ymm2   # r[i] broadcast to all lanes

    xor %rdi, %rdi
    mov %r12, %rsi
    and $-4, %rsi
.inner_loop:
    cmp %rsi, %rdi
    jge .inner_tail

    vmovupd (%r14,%rdi,8), %ymm4   # A[i, j:j+4]
    vmovupd (%rbp,%rdi,8), %ymm5   # p[j:j+4]
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0    # accumulate dot product

    vmovupd (%r15,%rdi,8), %ymm7   # s[j:j+4]
    vmulpd  %ymm4, %ymm2, %ymm8    # A[i,j:j+4] * r[i]
    vaddpd  %ymm8, %ymm7, %ymm7
    vmovupd %ymm7, (%r15,%rdi,8)

    add $4, %rdi
    jmp .inner_loop
.inner_tail:
    cmp %r12, %rdi
    jge .inner_done

    vmovsd (%r14,%rdi,8), %xmm4
    vmovsd (%rbp,%rdi,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3

    vmovsd (%r15,%rdi,8), %xmm7
    vmulsd %xmm4, %xmm2, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    vmovsd %xmm7, (%r15,%rdi,8)

    inc %rdi
    jmp .inner_tail
.inner_done:
    vextractf128 $1, %ymm0, %xmm9
    vaddpd %xmm9, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx)

    lea (%r14,%r12,8), %r14
    add $8, %rbx
    add $8, %r10
    inc %r8
    jmp .outer_loop
.outer_done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
