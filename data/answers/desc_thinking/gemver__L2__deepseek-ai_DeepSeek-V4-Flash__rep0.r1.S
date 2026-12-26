.text
.globl gemver
.type gemver, @function

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    # Save parameters
    mov %rdi, %r8           # n
    movsd %xmm0, -8(%rbp)   # alpha
    movsd %xmm1, -16(%rbp)  # beta
    mov %rdx, %r9           # A
    mov %rcx, %r10          # u1

    # Stack arguments are at (after 5 pushes + 64 sub = 104 bytes from entry rsp):
    # rbp = entry_rsp - 40 - 64 = entry_rsp - 104
    # stack args at entry_rsp+8 = rbp+112
    # v1 = 112(%rbp), u2 = 120(%rbp), v2 = 128(%rbp), w = 136(%rbp), x = 144(%rbp), y = 152(%rbp), z = 160(%rbp)
    mov 112(%rbp), %rbx     # v1
    mov 120(%rbp), %r12     # u2
    mov 128(%rbp), %r13     # v2
    mov 136(%rbp), %r14     # w
    mov 144(%rbp), %r15     # x
    mov 152(%rbp), %rax
    mov %rax, -24(%rbp)     # y
    mov 160(%rbp), %rax
    mov %rax, -32(%rbp)     # z

    # Now registers: r8=n, r9=A, r10=u1, rbx=v1, r12=u2, r13=v2, r14=w, r15=x
    # -24(%rbp)=y, -32(%rbp)=z

    # ========== STEP 1: A = A + u1*v1^T + u2*v2^T ==========
    xor %rsi, %rsi               # i = 0
.L1_row:
    cmp %r8, %rsi
    jge .L1_done

    mov %rsi, %rax
    imul %r8, %rax               # i*n
    lea (%r9,%rax,8), %rdi       # &A[i*n]

    movsd (%r10,%rsi,8), %xmm0   # u1[i]
    vbroadcastsd %xmm0, %ymm2
    movsd (%r12,%rsi,8), %xmm0   # u2[i]
    vbroadcastsd %xmm0, %ymm3

    xor %rdx, %rdx               # j = 0
.L1_col:
    mov %r8, %rcx
    sub %rdx, %rcx               # remaining = n - j
    cmp $4, %rcx
    jl .L1_scalar

    vmovupd (%rbx,%rdx,8), %ymm4   # v1[j..j+3]
    vmovupd (%r13,%rdx,8), %ymm5   # v2[j..j+3]
    vmovupd (%rdi,%rdx,8), %ymm6   # A[j..j+3]

    vmulpd %ymm2, %ymm4, %ymm7
    vmulpd %ymm3, %ymm5, %ymm8
    vaddpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6

    vmovupd %ymm6, (%rdi,%rdx,8)
    add $4, %rdx
    jmp .L1_col

.L1_scalar:
    cmp %r8, %rdx
    jge .L1_next_row

    movsd (%rbx,%rdx,8), %xmm4
    mulsd %xmm0, %xmm4           # u1[i]*v1[j]
    movsd (%r13,%rdx,8), %xmm5
    mulsd %xmm0, %xmm5           # u2[i]*v2[j]
    addsd %xmm5, %xmm4
    movsd (%rdi,%rdx,8), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rdi,%rdx,8)
    inc %rdx
    jmp .L1_scalar

.L1_next_row:
    inc %rsi
    jmp .L1_row

.L1_done:

    # ========== STEP 2: x = x + beta * A^T * y + z ==========
    movsd -16(%rbp), %xmm0       # beta
    mov -24(%rbp), %r10          # y pointer
    mov -32(%rbp), %r11          # z pointer

    xor %rsi, %rsi               # j = 0
.L2_j:
    cmp %r8, %rsi
    jge .L2_done

    xorpd %xmm1, %xmm1           # sum = 0.0
    xor %rdx, %rdx               # i = 0
.L2_i:
    mov %rdx, %rax
    imul %r8, %rax
    add %rsi, %rax               # i*n + j
    movsd (%r9,%rax,8), %xmm2    # A[i*n+j]
    movsd (%r10,%rdx,8), %xmm3   # y[i]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rdx
    cmp %r8, %rdx
    jl .L2_i

    mulsd %xmm0, %xmm1           # beta*sum
    movsd (%r11,%rsi,8), %xmm2   # z[j]
    addsd %xmm2, %xmm1
    movsd (%r15,%rsi,8), %xmm2   # x[j]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r15,%rsi,8)

    inc %rsi
    jmp .L2_j
.L2_done:

    # ========== STEP 3: w = w + alpha * A * x ==========
    movsd -8(%rbp), %xmm0        # alpha

    xor %rsi, %rsi               # i = 0
.L3_i:
    cmp %r8, %rsi
    jge .L3_done

    xorpd %xmm1, %xmm1           # sum = 0.0
    mov %rsi, %rax
    imul %r8, %rax
    lea (%r9,%rax,8), %rdi       # &A[i*n]

    xor %rdx, %rdx               # j = 0
.L3_j:
    cmp %r8, %rdx
    jge .L3_store

    movsd (%rdi,%rdx,8), %xmm2   # A[i*n+j]
    movsd (%r15,%rdx,8), %xmm3   # x[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rdx
    jmp .L3_j

.L3_store:
    mulsd %xmm0, %xmm1           # alpha*sum
    movsd (%r14,%rsi,8), %xmm2   # w[i]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r14,%rsi,8)

    inc %rsi
    jmp .L3_i
.L3_done:

    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size gemver, .-gemver
