.globl bicg
.text
bicg:
    push %r12
    push %r13
    push %r14
    mov 32(%rsp), %r11        # r11 = pointer to r array (7th stack argument)

    # ---- zero s array (m doubles) ----
    mov %rdi, %r10
    mov %rcx, %rax
.Lzero_loop:
    cmp $4, %r10
    jl .Lzero_tail
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    add $32, %rax
    sub $4, %r10
    jmp .Lzero_loop
.Lzero_tail:
    cmp $0, %r10
    je .Lzero_done
.Lzero_tail_loop:
    movq $0, (%rax)
    add $8, %rax
    dec %r10
    jnz .Lzero_tail_loop
.Lzero_done:

    mov %rdi, %r10
    shl $3, %r10               # r10 = m*8  (row stride in bytes)

    # rdi = m, rsi = n, rdx = A (row base), rcx = s (fixed base),
    # r8 = q (write pointer), r9 = p (fixed base), r11 = r (read pointer)

.Louter_loop:
    test %rsi, %rsi
    jz .Louter_done

    mov %rdx, %r12             # A row traveling pointer
    mov %r9, %r13              # p traveling pointer
    mov %rcx, %r14             # s traveling pointer
    mov %rdi, %rax             # inner loop counter = m

    vbroadcastsd (%r11), %ymm4 # ymm4 = r[i] broadcast
    vxorpd %ymm5, %ymm5, %ymm5 # qacc = 0

.Linner_loop:
    cmp $4, %rax
    jl .Linner_tail
    vmovupd (%r12), %ymm0       # A chunk
    vmovupd (%r13), %ymm1       # p chunk
    vmulpd %ymm0, %ymm1, %ymm2  # A*p
    vaddpd %ymm2, %ymm5, %ymm5  # qacc += A*p
    vmovupd (%r14), %ymm3       # current s chunk
    vmulpd %ymm0, %ymm4, %ymm6  # A*r_i
    vaddpd %ymm6, %ymm3, %ymm3  # s += A*r_i
    vmovupd %ymm3, (%r14)
    add $32, %r12
    add $32, %r13
    add $32, %r14
    sub $4, %rax
    jmp .Linner_loop

.Linner_tail:
    vextractf128 $1, %ymm5, %xmm7
    vaddpd %xmm7, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5  # xmm5[0] = full horizontal sum

    cmp $0, %rax
    je .Lstore_q

.Lremainder_loop:
    vmovsd (%r12), %xmm0
    vmovsd (%r13), %xmm1
    vmulsd %xmm1, %xmm0, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5
    vmovsd (%r14), %xmm3
    vmulsd %xmm4, %xmm0, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3
    vmovsd %xmm3, (%r14)
    add $8, %r12
    add $8, %r13
    add $8, %r14
    dec %rax
    jnz .Lremainder_loop

.Lstore_q:
    vmovsd %xmm5, (%r8)

    add $8, %r8
    add $8, %r11
    add %r10, %rdx
    dec %rsi
    jmp .Louter_loop

.Louter_done:
    pop %r14
    pop %r13
    pop %r12
    ret
