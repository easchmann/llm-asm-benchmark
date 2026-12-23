    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rsi, %rbx          # n
    movq %rdx, %r14          # A base
    movq %rcx, %r15          # B base

    # compute strides in bytes
    leaq (%rbx,%rbx,8), %r12   # 8*n (j stride)
    imulq %rbx, %r12            # 8*n*n (i stride) — actually we need separate; fix below
    # Better: compute separately
    leaq (%rbx,%rbx,8), %r12   # r12 = 8*n
    movq %r12, %r13
    imulq %rbx, %r13            # r13 = 8*n*n

    # Loop over tsteps
1:
    # Sweep A -> B
    # for i from 1 to n-2
    movq $1, %r8               # i counter
    cmpq $1, %rbx              # if n <= 2, no interior
    jle 4f
    jmp 2f

    .align 16
2:
    # for j from 1 to n-2
    movq $1, %r9               # j counter
    cmpq %rbx, %r8
    jge 1f
    # compute base ptrs for i,j -> A_ij = A + (i*n + j)*n*8 + 8
    # we will compute each time

    .align 16
3:
    # We are at i=%r8, j=%r9
    # compute A_base_ij = A + (i*n + j)*n*8
    # and B_base_ij similarly
    movq %r8, %rax
    imulq %rbx, %rax          # i*n
    addq %r9, %rax            # i*n + j
    imulq %rbx, %rax          # (i*n + j)*n
    shlq $3, %rax             # *8

    movq %rax, %r10           # offset start
    addq $8, %r10             # +8 (k=1 start)

    movq %r14, %rdx
    addq %r10, %rdx           # A_base_ij (pointer to A[i][j][1])
    movq %r15, %rcx
    addq %r10, %rcx           # B_base_ij

    # k vector loop: process k=1.. (n-2), step 4
    movq $1, %r11             # k counter
    movq %rbx, %rax
    subq $2, %rax             # n-2
    cmpq $1, %rax
    jl 4f                     # no k interior? shouldn't happen if n>2

    # vector loop for k in 1.. (n-2) step 4
    movq %r11, %rsi           # rsi = k
    .align 16
5:
    # If rsi >= n-1 break
    leaq -1(%rbx), %rax
    cmpq %rax, %rsi
    jge 6f                    # scalar tail if needed

    # Check if we have at least 4 elements? We'll do vector for full groups only.
    # compute end = min(rsi+3, n-2)
    movq %rsi, %rdi
    addq $3, %rdi             # rdi = rsi+3
    movq %rbx, %rax
    subq $2, %rax             # n-2
    cmpq %rax, %rdi
    jg 6f                     # if rsi+3 > n-2, do scalar tail

    # vector loop body
    # load A[k-1], A[k], A[k+1] and neighbor rows/planes
    # offset for current k in bytes: (k-1)*8, k*8, (k+1)*8
    # We'll compute address of A center = A_base + (k-1)*8 (since base already points to k=1)
    # So A_center = A_base + (rsi-1)*8
    leaq -1(%rsi), %rax
    shlq $3, %rax             # (k-1)*8
    movq %rax, %r10

    # A_left  = A_base + (k-2)*8
    # A_right = A_base + k*8
    # Actually use unaligned loads
    vmovupd (%rdx,%rax), %ymm0        # A[k] (index rsi)
    subq $8, %rax
    vmovupd (%rdx,%rax), %ymm1        # A[k-1]
    addq $16, %rax
    vmovupd (%rdx,%rax), %ymm2        # A[k+1]

    # i-1 row: offset -r13
    movq %r10, %rax
    subq %r13, %rax
    vmovupd (%rdx,%rax), %ymm3        # A[i-1][j][k]
    # i+1 row: offset +r13
    movq %r10, %rax
    addq %r13, %rax
    vmovupd (%rdx,%rax), %ymm4

    # j-1 row: offset -r12
    movq %r10, %rax
    subq %r12, %rax
    vmovupd (%rdx,%rax), %ymm5
    # j+1 row: offset +r12
    movq %r10, %rax
    addq %r12, %rax
    vmovupd (%rdx,%rax), %ymm6

    # Sum: left+right + i-1 + i+1 + j-1 + j+1 - 6*center
    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7
    vaddpd %ymm4, %ymm7, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7
    vaddpd %ymm6, %ymm7, %ymm7

    # 6*center
    movq $6, %rax
    vmovq %rax, %xmm8
    vpbroadcastq %xmm8, %ymm8
    vmulpd %ymm0, %ymm8, %ymm8

    vsubpd %ymm8, %ymm7, %ymm7

    # multiply by 0.125
    movq $0x3FB0000000000000, %rax   # 0.125 in double
    vmovq %rax, %xmm8
    vpbroadcastq %xmm8, %ymm8
    vmulpd %ymm8, %ymm7, %ymm7

    # B = A + (sum*0.125)
    vaddpd %ymm0, %ymm7, %ymm7

    # store to B
    vmovupd %ymm7, (%rcx,%r10)

    # advance k by 4
    addq $4, %rsi
    jmp 5b

    .align 16
6:
    # scalar tail for remaining k
    cmpq %rbx, %rsi
    jge 7f
    leaq -1(%rbx), %rax
    cmpq %rax, %rsi
    jge 7f
    # scalar one element
    # load A[k], neighbors
    leaq -1(%rsi), %rax
    shlq $3, %rax              # offset
    movq %rax, %r10
    movsd (%rdx,%rax), %xmm0   # A[k]
    subq $8, %rax
    movsd (%rdx,%rax), %xmm1   # A[k-1]
    addq $16, %rax
    movsd (%rdx,%rax), %xmm2   # A[k+1]

    movq %r10, %rax
    subq %r13, %rax
    movsd (%rdx,%rax), %xmm3
    addq %r13, %rax
    addq %r13, %rax
    movsd (%rdx,%rax), %xmm4
    subq %r13, %rax

    movq %r10, %rax
    subq %r12, %rax
    movsd (%rdx,%rax), %xmm5
    addq %r12, %rax
    addq %r12, %rax
    movsd (%rdx,%rax), %xmm6

    vaddsd %xmm1, %xmm2, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vaddsd %xmm5, %xmm7, %xmm7
    vaddsd %xmm6, %xmm7, %xmm7

    movq $6, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm0, %xmm8
    subsd %xmm8, %xmm7
    movq $0x3FB0000000000000, %rax
    movq %rax, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm7, (%rcx,%r10)

    incq %rsi
    jmp 6b

7:
    # next j
    incq %r9
    cmpq %rbx, %r9
    jge 8f
    jmp 3b

8:
    # next i
    incq %r8
    cmpq %rbx, %r8
    jge 4f
    jmp 2b

4:
    # Sweep B -> A (same code but swap rdx/rcx, base pointers)
    movq %r15, %r14   # temporarily swap? easier: duplicate loop with registers swapped
    # Actually we can reuse same structure by loop until tsteps done; we'll just do a second pass by code duplication.

    # For simplicity, we'll implement Sweep B->A by calling a macro-like approach
    # We'll write another loop similar but with rdx = B, rcx = A

    # Save A in r14, B in r15 already
    # First sweep done. Now second sweep:
    # We'll reuse the same code but with source/dest swapped.
    # This is cumbersome to duplicate fully; instead use a flag and jump.
    # We'll branch based on which sweep we are in — easiest: just duplicate the whole inner loops.
    # We'll do it now.

    # Sweep B -> A
    movq $1, %r8
    cmpq $1, %rbx
    jle 12f
    jmp 10f
    .align 16
10:
    movq $1, %r9
    cmpq %rbx, %r8
    jge 11f
    .align 16
13:
    # compute A_base_ij for B as source, A as dest
    movq %r8, %rax
    imulq %rbx, %rax
    addq %r9, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    movq %rax, %r10
    addq $8, %r10

    movq %r15, %rdx   # B source
    addq %r10, %rdx   # B_base_ij
    movq %r14, %rcx   # A dest
    addq %r10, %rcx

    movq $1, %rsi
    movq %rbx, %rax
    subq $2, %rax
    cmpq $1, %rax
    jl 14f

    .align 16
15:
    leaq -1(%rbx), %rax
    cmpq %rax, %rsi
    jge 16f
    movq %rsi, %rdi
    addq $3, %rdi
    movq %rbx, %rax
    subq $2, %rax
    cmpq %rax, %rdi
    jg 16f

    leaq -1(%rsi), %rax
    shlq $3, %rax
    movq %rax, %r10

    vmovupd (%rdx,%rax), %ymm0
    subq $8, %rax
    vmovupd (%rdx,%rax), %ymm1
    addq $16, %rax
    vmovupd (%rdx,%rax), %ymm2

    movq %r10, %rax
    subq %r13, %rax
    vmovupd (%rdx,%rax), %ymm3
    addq %r13, %rax
    addq %r13, %rax
    vmovupd (%rdx,%rax), %ymm4
    subq %r13, %rax

    movq %r10, %rax
    subq %r12, %rax
    vmovupd (%rdx,%rax), %ymm5
    addq %r12, %rax
    addq %r12, %rax
    vmovupd (%rdx,%rax), %ymm6

    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7
    vaddpd %ymm4, %ymm7, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7
    vaddpd %ymm6, %ymm7, %ymm7

    movq $6, %rax
    vmovq %rax, %xmm8
    vpbroadcastq %xmm8, %ymm8
    vmulpd %ymm0, %ymm8, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7

    movq $0x3FB0000000000000, %rax
    vmovq %rax, %xmm8
    vpbroadcastq %xmm8, %ymm8
    vmulpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%rcx,%r10)

    addq $4, %rsi
    jmp 15b

16:
    cmpq %rbx, %rsi
    jge 17f
    leaq -1(%rbx), %rax
    cmpq %rax, %rsi
    jge 17f
    leaq -1(%rsi), %rax
    shlq $3, %rax
    movq %rax, %r10
    movsd (%rdx,%rax), %xmm0
    subq $8, %rax
    movsd (%rdx,%rax), %xmm1
    addq $16, %rax
    movsd (%rdx,%rax), %xmm2

    movq %r10, %rax
    subq %r13, %rax
    movsd (%rdx,%rax), %xmm3
    addq %r13, %rax
    addq %r13, %rax
    movsd (%rdx,%rax), %xmm4
    subq %r13, %rax

    movq %r10, %rax
    subq %r12, %rax
    movsd (%rdx,%rax), %xmm5
    addq %r12, %rax
    addq %r12, %rax
    movsd (%rdx,%rax), %xmm6

    vaddsd %xmm1, %xmm2, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vaddsd %xmm5, %xmm7, %xmm7
    vaddsd %xmm6, %xmm7, %xmm7

    movq $6, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm0, %xmm8
    subsd %xmm8, %xmm7
    movq $0x3FB0000000000000, %rax
    movq %rax, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm7, (%rcx,%r10)

    incq %rsi
    jmp 16b

17:
    incq %r9
    cmpq %rbx, %r9
    jge 18f
    jmp 13b

18:
    incq %r8
    cmpq %rbx, %r8
    jge 12f
    jmp 10b

12:
    decq %rdi   # decrement tsteps
    jg 1b

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size heat3d, .-heat3d
