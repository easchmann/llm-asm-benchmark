.section .rodata
.align 32
one_third:
    .long 0x55555555, 0x3fd55555   # 1/3 as double (low 64 bits)
    .long 0x55555555, 0x3fd55555   # duplicate for 128-bit load
    .long 0x55555555, 0x3fd55555   # duplicate for 256-bit load
    .long 0x55555555, 0x3fd55555

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq %rbp
    movq %rsp, %rbp

    # Load 1/3 into xmm0 and broadcast to ymm0
    vmovsd one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    testq %rdi, %rdi
    jz .Ldone

.Louter_loop:
    # ---------- First inner loop: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------
    # src = A (rdx), dest = B (rcx)
    movq %rdx, %r8        # r8 = src
    movq %rcx, %r9        # r9 = dest
    call .Lcompute_inner   # compute for current src/dest

    # ---------- Second inner loop: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------
    # src = B (rcx), dest = A (rdx)
    movq %rcx, %r8        # r8 = src
    movq %rdx, %r9        # r9 = dest
    call .Lcompute_inner   # compute for swapped src/dest

    decq %rdi
    jnz .Louter_loop

.Ldone:
    vzeroupper
    popq %rbp
    ret

# ---------------------------------------------------------------------
# Helper: compute dest[i] = (src[i-1]+src[i]+src[i+1])/3 for i=1..n-2
# Inputs: r8 = src, r9 = dest, rsi = n, ymm0 = 1/3 (vec), xmm0 = 1/3
# Clobbers: r10, r11, ymm1-ymm3, xmm1-xmm4
# ---------------------------------------------------------------------
.Lcompute_inner:
    # Vector loop: process 4 doubles per iteration (i = 1,5,9,... while i <= n-5)
    leaq -5(%rsi), %r10      # r10 = n-5
    movq $1, %r11            # r11 = i (starts at 1)
    cmpq %r10, %r11
    jg .Lscalar_loop         # skip vector loop if n < 6

    .p2align 4
.Lvec_loop:
    # Load three vectors: src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    vmovupd -8(%r8,%r11,8), %ymm1       # src[i-1] ... src[i+2]
    vmovupd (%r8,%r11,8), %ymm2         # src[i]   ... src[i+3]
    vmovupd 8(%r8,%r11,8), %ymm3        # src[i+1] ... src[i+4]

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1          # multiply by 1/3

    vmovupd %ymm1, (%r9,%r11,8)         # store to dest[i..i+3]

    addq $4, %r11
    cmpq %r10, %r11
    jle .Lvec_loop

.Lscalar_loop:
    # Scalar loop for remaining i from r11 to n-2
    leaq -2(%rsi), %r10      # r10 = n-2
    cmpq %r10, %r11
    jg .Linner_done

    .p2align 4
.Lscalar_body:
    vmovsd -8(%r8,%r11,8), %xmm1   # src[i-1]
    vmovsd (%r8,%r11,8), %xmm2     # src[i]
    vmovsd 8(%r8,%r11,8), %xmm3    # src[i+1]

    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1     # multiply by 1/3

    vmovsd %xmm1, (%r9,%r11,8)     # dest[i]

    incq %r11
    cmpq %r10, %r11
    jle .Lscalar_body

.Linner_done:
    ret

.size jacobi1d, .-jacobi1d
