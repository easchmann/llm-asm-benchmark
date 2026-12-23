.globl heat3d
.text

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # align stack

    # if n < 3, return immediately
    cmpq $3, %rsi
    jl .Lreturn

    movq %rsi, %rbp          # rbp = n
    movq %rdi, %rbx          # rbx = tsteps
    movq %rdx, %r12          # r12 = A
    movq %rcx, %r13          # r13 = B

    leaq -2(%rbp), %r14      # r14 = n-2 (loop upper bound)
    movq %rbp, %r15
    imulq %rbp, %r15         # r15 = n*n (plane size)

    # loop counters
    xorl %r11d, %r11d        # used as zero for some loops

.Ltsteps:
    cmpq $0, %rbx
    je .Lreturn

    # ============ PHASE 1: B = stencil(A) ============
    # i loop: i = 1 to n-2
    movq $1, %r9             # i 
.Lphase1_i:
    cmpq %r14, %r9
    jg .Lphase1_done

    # j loop: j = 1 to n-2
    movq $1, %r10            # j
.Lphase1_j:
    cmpq %r14, %r10
    jg .Lphase1_j_done

    # compute base addresses for this (i,j)
    movq %r9, %rax
    imulq %r15, %rax         # i * n*n
    movq %r10, %rdx
    imulq %rbp, %rdx         # j * n
    addq %rax, %rdx
    shlq $3, %rdx            # byte offset = (i*n*n + j*n) * 8

    # pointers relative to base for k = 1..n-2
    # current: A_base + offset
    movq %r12, %rcx
    addq %rdx, %rcx          # &A[i][j][0]
    addq $8, %rcx            # k=1

    movq %r13, %rsi
    addq %rdx, %rsi
    addq $8, %rsi            # &B[i][j][1]

    # neighbor in i+1
    movq %r12, %rdi
    addq %r15, %rdi
    shlq $3, %rdi            # n*n*8
    addq %rdx, %rdi
    addq $8, %rdi            # &A[i+1][j][1]

    # neighbor in i-1
    movq %r12, %r8
    subq %r15, %r8
    shlq $3, %r8
    addq %rdx, %r8
    addq $8, %r8             # &A[i-1][j][1]

    # neighbor in j+1
    movq %r12, %rax
    addq %rbp, %rax
    shlq $3, %rax            # n*8
    addq %rdx, %rax
    addq $8, %rax            # &A[i][j+1][1]

    # neighbor in j-1
    movq %r12, %r9           # reuse r9 (will be overwritten)
    subq %rbp, %r9
    shlq $3, %r9
    addq %rdx, %r9
    addq $8, %r9             # &A[i][j-1][1]

    # k: 1 to n-2, vectorize by 4 (AVX)
    movq $1, %rdx            # k
    movq %r14, %rax
    subq $1, %rax            # last interior k = n-2

.Lphase1_k_vec:
    leaq 3(%rdx), %rsi_check
    cmpq %rsi_check, %rax
    jl .Lphase1_k_scalar

    # load current A element
    vmovupd (%rcx), %ymm0
    # A[i+1]
    vmovupd (%rdi), %ymm1
    # A[i-1]
    vmovupd (%r8), %ymm2
    # A[i][j+1]
    vmovupd (%rax), %ymm3
    # A[i][j-1]
    vmovupd (%r9), %ymm4
    # A[k+1]
    vmovupd 8(%rcx), %ymm5
    # A[k-1]
    vmovupd -8(%rcx), %ymm6

    # compute: 0.125*(A[i+1] - 2*A[i] + A[i-1]) + ... similar
    vsubpd %ymm0, %ymm1, %ymm7
    vsubpd %ymm0, %ymm2, %ymm8
    vsubpd %ymm0, %ymm3, %ymm9
    vsubpd %ymm0, %ymm4, %ymm10
    vsubpd %ymm0, %ymm5, %ymm11
    vsubpd %ymm0, %ymm6, %ymm12

    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm9, %ymm7, %ymm7
    vaddpd %ymm10, %ymm7, %ymm7
    vaddpd %ymm11, %ymm7, %ymm7
    vaddpd %ymm12, %ymm7, %ymm7

    # multiply by 0.125
    vmulpd %ymm7, %ymm7, %ymm7   # actually need constant 0.125
    # We'll load 0.125 into ymm13
    vbroadcastsd .Lconst_0_125(%rip), %ymm13
    vmulpd %ymm13, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    # store to B
    vmovupd %ymm7, (%rsi)

    # advance pointers by 4*8 bytes
    addq $32, %rcx
    addq $32, %rsi
    addq $32, %rdi
    addq $32, %r8
    addq $32, %rax
    addq $32, %r9

    addq $4, %rdx
    jmp .Lphase1_k_vec

.Lphase1_k_scalar:
    cmpq %rax, %rdx
    jg .Lphase1_k_done
    # scalar one element
    movsd (%rcx), %xmm0
    movsd (%rdi), %xmm1
    subsd %xmm0, %xmm1
    movsd (%r8), %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd (%rax), %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd (%r9), %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd 8(%rcx), %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd -8(%rcx), %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd .Lconst_0_125(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)

    addq $8, %rcx
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %r8
    addq $8, %rax
    addq $8, %r9
    incq %rdx
    jmp .Lphase1_k_scalar

.Lphase1_k_done:
    # next j
    incq %r10
    jmp .Lphase1_j

.Lphase1_j_done:
    # next i
    incq %r9
    jmp .Lphase1_i

.Lphase1_done:

    # ============ PHASE 2: A = stencil(B) ============
    # same structure but swap A and B
    movq $1, %r9
.Lphase2_i:
    cmpq %r14, %r9
    jg .Lphase2_done

    movq $1, %r10
.Lphase2_j:
    cmpq %r14, %r10
    jg .Lphase2_j_done

    movq %r9, %rax
    imulq %r15, %rax
    movq %r10, %rdx
    imulq %rbp, %rdx
    addq %rax, %rdx
    shlq $3, %rdx

    # current: B + offset
    movq %r13, %rcx
    addq %rdx, %rcx
    addq $8, %rcx

    # destination: A + offset
    movq %r12, %rsi
    addq %rdx, %rsi
    addq $8, %rsi

    # B[i+1]
    movq %r13, %rdi
    addq %r15, %rdi
    shlq $3, %rdi
    addq %rdx, %rdi
    addq $8, %rdi

    # B[i-1]
    movq %r13, %r8
    subq %r15, %r8
    shlq $3, %r8
    addq %rdx, %r8
    addq $8, %r8

    # B[j+1]
    movq %r13, %rax
    addq %rbp, %rax
    shlq $3, %rax
    addq %rdx, %rax
    addq $8, %rax

    # B[j-1]
    movq %r13, %r9
    subq %rbp, %r9
    shlq $3, %r9
    addq %rdx, %r9
    addq $8, %r9

    movq $1, %rdx
    movq %r14, %rax
    subq $1, %rax

.Lphase2_k_vec:
    leaq 3(%rdx), %rdi_check
    cmpq %rdi_check, %rax
    jl .Lphase2_k_scalar

    vmovupd (%rcx), %ymm0
    vmovupd (%rdi), %ymm1
    vmovupd (%r8), %ymm2
    vmovupd (%rax), %ymm3
    vmovupd (%r9), %ymm4
    vmovupd 8(%rcx), %ymm5
    vmovupd -8(%rcx), %ymm6

    vsubpd %ymm0, %ymm1, %ymm7
    vsubpd %ymm0, %ymm2, %ymm8
    vsubpd %ymm0, %ymm3, %ymm9
    vsubpd %ymm0, %ymm4, %ymm10
    vsubpd %ymm0, %ymm5, %ymm11
    vsubpd %ymm0, %ymm6, %ymm12

    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm9, %ymm7, %ymm7
    vaddpd %ymm10, %ymm7, %ymm7
    vaddpd %ymm11, %ymm7, %ymm7
    vaddpd %ymm12, %ymm7, %ymm7

    vbroadcastsd .Lconst_0_125(%rip), %ymm13
    vmulpd %ymm13, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7
    vmovupd %ymm7, (%rsi)

    addq $32, %rcx
    addq $32, %rsi
    addq $32, %rdi
    addq $32, %r8
    addq $32, %rax
    addq $32, %r9

    addq $4, %rdx
    jmp .Lphase2_k_vec

.Lphase2_k_scalar:
    cmpq %rax, %rdx
    jg .Lphase2_k_done
    movsd (%rcx), %xmm0
    movsd (%rdi), %xmm1
    subsd %xmm0, %xmm1
    movsd (%r8), %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd (%rax), %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd (%r9), %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd 8(%rcx), %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd -8(%rcx), %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd .Lconst_0_125(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)

    addq $8, %rcx
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %r8
    addq $8, %rax
    addq $8, %r9
    incq %rdx
    jmp .Lphase2_k_scalar

.Lphase2_k_done:
    incq %r10
    jmp .Lphase2_j

.Lphase2_j_done:
    incq %r9
    jmp .Lphase2_i

.Lphase2_done:
    decq %rbx
    jmp .Ltsteps

.Lreturn:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Lconst_0_125:
    .double 0.125
