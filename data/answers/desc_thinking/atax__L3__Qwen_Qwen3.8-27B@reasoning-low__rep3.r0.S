    .globl atax
    .text
    .type atax, @function

atax:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %rbx      # rbx = A
    mov %rcx, %r14      # r14 = x
    mov %r8, %r15       # r15 = y
    mov %r9, %r11       # r11 = tmp

    # r10 = n * 8 (row stride in bytes)
    mov %r13, %r10
    shl $3, %r10

    # ===== Step 1: tmp = A * x =====
    # tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    lea (%rbx), %rdx        # rdx = pointer to current row
    xor %rax, %rax          # rax = i = 0

.Lstep1:
    cmp %r12, %rax
    jge .Lstep1_done

    # Dot product of row [rdx, rdx+n*8) with [r14, r14+n*8)
    mov %r13, %rcx
    mov %rcx, %r8
    shr $2, %r8             # r8 = n / 4 (number of 4-wide groups)
    and $3, %rcx            # rcx = n % 4 (remainder)

    xorps %ymm0, %ymm0
    lea (%rdx), %rsi        # row pointer
    lea (%r14), %r9         # x pointer

.Ls1_main:
    test %r8, %r8
    jz .Ls1_rem
    movupd (%rsi), %ymm1
    movupd (%r9), %ymm2
    mulpd %ymm2, %ymm1
    addpd %ymm1, %ymm0
    addq $32, %rsi
    addq $32, %r9
    decq %r8
    jmp .Ls1_main

.Ls1_rem:
    test %rcx, %rcx
    jz .Ls1_hsum
    decq %rcx
    movsd (%rsi), %xmm1
    addsq $8, %rsi
    movsd (%r9), %xmm2
    addsq $8, %r9
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    jmp .Ls1_rem

.Ls1_hsum:
    # Horizontal sum: ymm0 = [s0, s1, s2, s3] -> s0+s1+s2+s3 in xmm0
    movaps %ymm0, %ymm1
    shufpd $0x11, %ymm1         # ymm1 = [s1, s0, s3, s2]
    addpd %ymm1, %ymm0          # ymm0 = [s0+s1, s0+s1, s2+s3, s2+s3]
    vextractf128 $1, %ymm0, %ymm1  # xmm1 = [s2+s3, s2+s3]
    addsd %xmm1, %xmm0          # xmm0 = (s0+s1) + (s2+s3)

    movsd %xmm0, (%r11, %rax, 8)
    addq %r10, %rdx
    incq %rax
    jmp .Lstep1

.Lstep1_done:
    vzeroupper

    # ===== Step 2: y = A^T * tmp =====
    # y[j] = sum_{i=0}^{m-1} A[i*n+j] * tmp[i]
    xor %rax, %rax          # rax = j = 0

.Lstep2:
    cmp %r13, %rax
    jge .Lstep2_done

    xorps %xmm0, %xmm0
    lea (%rbx, %rax, 8), %rdx   # rdx = &A[0*n + j]
    lea (%r11), %rsi            # rsi = &tmp[0]
    mov %r12, %rcx              # rcx = m

.Ls2_inner:
    test %rcx, %rcx
    jz .Ls2_store
    decq %rcx
    movsd (%rdx), %xmm1
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq %r10, %rdx
    addq $8, %rsi
    jmp .Ls2_inner

.Ls2_store:
    movsd %xmm0, (%r15, %rax, 8)
    incq %rax
    jmp .Lstep2

.Lstep2_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size atax, .-atax
