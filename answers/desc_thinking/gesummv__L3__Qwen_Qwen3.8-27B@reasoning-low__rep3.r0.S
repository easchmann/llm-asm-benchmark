    .globl gesummv
    .text
    .p2align 4

gesummv:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11

    # Arguments (System V x86-64):
    # rdi=n, rsi=alpha, rdx=beta, rcx=A, r8=B, r9=tmp
    # [rsp+64]=x, [rsp+72]=y  (after 7 pushes = 56 bytes)

    mov %rdi, %r12          # r12 = n
    movsd %rsi, %xmm6       # xmm6 = alpha
    movsd %rdx, %xmm7       # xmm7 = beta
    mov %rcx, %rbx          # rbx = A
    mov %r8, %r11           # r11 = B
    mov %r9, %r15           # r15 = tmp
    mov 64(%rsp), %r14      # r14 = x
    mov 72(%rsp), %r13      # r13 = y

    # Precompute n/4 and n%4
    mov %r12, %r10
    shr $2, %r10            # r10 = n/4 (full 4-element groups)
    mov %r12, %rax
    and $3, %rax
    mov %rax, %r9           # r9 = n%4 (tail count)

    # ================================================================
    # Phase 1: tmp[i] = dot(A[i,:], x)  for i = 0..n-1
    # ================================================================
    mov %rbx, %rsi          # rsi = pointer to row 0 of A
    mov %r12, %rcx          # rcx = n (outer loop counter)

.Lp1_row:
    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0
    mov %r14, %rdx              # rdx = x pointer
    mov %rsi, %r8               # r8 = row walk pointer

    # 4-wide inner loop
    mov %r10, %rax
.Lp1_inner:
    vmovupd (%rdx), %ymm1
    vmovupd (%r8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $32, %rdx
    add $32, %r8
    dec %rax
    jnz .Lp1_inner

    # Scalar tail (at most 3 elements)
    mov %r9, %rax
    test %rax, %rax
    jz .Lp1_tail_done
.Lp1_tail_loop:
    movsd (%rdx), %xmm3
    movsd (%r8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    add $8, %rdx
    add $8, %r8
    dec %rax
    jnz .Lp1_tail_loop
.Lp1_tail_done:

    # Horizontal sum: ymm0 [a,b,c,d] -> xmm0 [a+b+c+d, a+b+c+d]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0       # [a+c, b+d]
    vshufpd $1, %xmm0, %xmm0, %xmm1  # [b+d, a+c]
    vaddpd %xmm1, %xmm0, %xmm0       # [sum, sum]

    # Store to tmp[row_index]
    mov %r12, %rax
    sub %rcx, %rax                    # rax = row index = n - rcx
    movsd %xmm0, (%r15,%rax,8)

    # Advance to next row
    lea (%rsi,%r12,8), %rsi
    dec %rcx
    jnz .Lp1_row

    # ================================================================
    # Phase 2: y[i] = alpha*tmp[i] + beta*dot(B[i,:], x)
    # ================================================================
    mov %r11, %rsi          # rsi = pointer to row 0 of B
    mov %r12, %rcx          # rcx = n

.Lp2_row:
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r14, %rdx
    mov %rsi, %r8

    # 4-wide inner loop
    mov %r10, %rax
.Lp2_inner:
    vmovupd (%rdx), %ymm1
    vmovupd (%r8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $32, %rdx
    add $32, %r8
    dec %rax
    jnz .Lp2_inner

    # Scalar tail
    mov %r9, %rax
    test %rax, %rax
    jz .Lp2_tail_done
.Lp2_tail_loop:
    movsd (%rdx), %xmm3
    movsd (%r8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    add $8, %rdx
    add $8, %r8
    dec %rax
    jnz .Lp2_tail_loop
.Lp2_tail_done:

    # Horizontal sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # xmm0 = dot(B[i,:], x)

    # y[i] = beta * dot + alpha * tmp[i]
    mov %r12, %rax
    sub %rcx, %rax                    # rax = row index
    movsd (%r15,%rax,8), %xmm1       # xmm1 = tmp[i]
    vmulsd %xmm6, %xmm1, %xmm1       # xmm1 = alpha * tmp[i]
    vmulsd %xmm7, %xmm0, %xmm0       # xmm0 = beta * dot
    vaddsd %xmm1, %xmm0, %xmm0       # xmm0 = beta*dot + alpha*tmp[i]

    movsd %xmm0, (%r13,%rax,8)       # y[i] = result

    # Advance to next row
    lea (%rsi,%r12,8), %rsi
    dec %rcx
    jnz .Lp2_row

    # Epilogue
    pop %r11
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
