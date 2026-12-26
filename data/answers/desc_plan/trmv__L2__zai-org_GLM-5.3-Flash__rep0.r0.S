# void trmv(long n, const double *L, const double *x, double *y)
#
# y = L x, where L is an n x n lower-triangular matrix stored row-major
# (element (i,j) at L[i*n+j], only j <= i meaningful), and x, y are
# length-n vectors. y is write-only.
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX (256-bit) for the
# vectorized inner dot product and scalar AVX-encoded SSE moves for the
# tail. No AVX-512, no FMA dependency, no function calls.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    push %rbx
    push %rbp
    push %r12
    push %r13

    # Incoming: rdi = n, rsi = L, rdx = x, rcx = y
    mov  %rdi, %r13           # r13 = n (outer loop bound), free rdi
    mov  %rsi, %r12           # r12 = row pointer, will point at L + i*n
    lea  (,%r13,8), %rbp      # rbp = 8*n = byte row stride
    # rdx keeps pointing at x[0]; rcx keeps pointing at y[i]

    xor  %rbx, %rbx           # rbx = i = 0

.Lrow_loop:
    # Current row: r12 -> L[i*n], rcx -> y[i], row length m = i+1
    lea  1(%rbx), %r11        # r11 = m = i + 1
    mov  %r11, %r9
    shr  $2, %r9              # r9 = number of full 4-element vector chunks
    mov  %r11, %r10
    and  $3, %r10             # r10 = scalar tail element count (0..3)

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

    mov  %r12, %rax           # rax = walking pointer into current row of L
    mov  %rdx, %r8            # r8 = walking pointer into x (from index 0)

    # ---- vectorized inner loop: 4 doubles per iteration ----
    test %r9, %r9
    jz   .Lreduce             # zero-trip guard for rows 0..2 and n = 1
.Lvec:
    vmovupd (%rax), %ymm1     # 4 doubles of the L row
    vmovupd (%r8),  %ymm2     # matching 4 doubles of x
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add  $32, %rax
    add  $32, %r8
    dec  %r9
    jnz  .Lvec

.Lreduce:
    # ---- horizontal reduction of ymm0 into the low 64 bits of xmm0 ----
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0   # add high 128 bits into low 128 bits
    movhlps %xmm0, %xmm1         # xmm1[63:0] = high double of xmm0
    vaddsd %xmm1, %xmm0, %xmm0   # scalar dot sum of the vectorized part

    # ---- scalar tail loop for the remaining 0..3 elements ----
    test %r10, %r10
    jz   .Lstore
.Ltail:
    vmovsd (%rax), %xmm1       # one double of the L row
    vmulsd (%r8), %xmm1, %xmm1 # times the matching x element
    vaddsd %xmm1, %xmm0, %xmm0
    add  $8, %rax
    add  $8, %r8
    dec  %r10
    jnz  .Ltail

.Lstore:
    vmovsd %xmm0, (%rcx)       # y[i] = dot product of row i with x[0..i]

    # ---- advance to next row ----
    add  $8, %rcx              # next y element
    add  %rbp, %r12            # next row start: + 8*n bytes
    inc  %rbx
    cmp  %r13, %rbx
    jb   .Lrow_loop            # loop while i < n

    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size trmv, .-trmv
