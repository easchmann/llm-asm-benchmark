    .text
    .globl mvt
    .type mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx              # rbx = n
    mov %rcx, %rbp              # rbp = y_1 base pointer
    mov %r9,  %r12              # r12 = A base pointer

    mov %rdi, %r13
    and $3, %r13                # r13 = n & 3 (scalar tail count)

    mov %rdi, %rax
    and $-4, %rax               # rax = n & ~3 (vector element count)
    shl $3, %rax                # rax = (n & ~3) * 8 bytes
    lea (%r12,%rax), %r15       # r15 = one-past end of vector portion of a row

    mov %rbx, %r14
    shl $3, %r14                # r14 = n * 8 = row stride in bytes

    /* ---------------- Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] ---------------- */
    xor %r10, %r10              # r10 = i
.Lrow_loop1:
    vxorpd %ymm0, %ymm0, %ymm0  # vector accumulator
    mov %r10, %rax
    imul %r14, %rax             # rax = i * (n*8)
    add %r12, %rax              # rax = row pointer = A + i*n (start of row i)
    mov %rbp, %rcx              # rcx = y_1 pointer
.Ljvec1:                        # main vector loop: 4 doubles per iteration
    cmp %r15, %rax
    jae .Ljtail1
    vmovupd (%rax), %ymm1
    vmulpd (%rcx), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rax
    add $32, %rcx
    jmp .Ljvec1
.Ljtail1:                       # scalar tail (n & 3 elements)
    test %r13, %r13
    jz .Lhsum1
    mov %r13, %r11
.Ljtailloop1:
    vmovsd (%rax), %xmm1
    vmulsd (%rcx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rax
    add $8, %rcx
    dec %r11
    jnz .Ljtailloop1
.Lhsum1:                        # horizontal sum of the 4 lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0  # lanes: [l0+l2, l1+l3]
    vhaddpd %xmm0, %xmm0, %xmm0 # lane0 = full sum
    vmovsd (%rsi,%r10,8), %xmm2 # x1[i]
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%r10,8)
    inc %r10
    cmp %rbx, %r10
    jb .Lrow_loop1

    /* ------------- Part 2: x2[i] += sum_j A[j*n+i]*y_2[j] (columns) ------------ */
    mov %r8, %r15               # r15 = y_2 base pointer
    mov %rbx, %rbp
    and $-4, %rbp               # rbp = n & ~3 (number of i's done vectorized)
    xor %r10, %r10              # r10 = i0 (start of current 4-wide block)
.Lblock_loop2:
    cmp %rbp, %r10
    jae .Ltail2
    vmovupd (%rdx,%r10,8), %ymm0        # acc = x2[i0..i0+3]
    lea (%r12,%r10,8), %rax             # rax = A + i0 (column start)
    mov %r15, %r8                       # r8 = y_2 pointer
    mov %rbx, %rcx                      # rcx = j counter = n
.Ljloop2:
    vbroadcastsd (%r8), %ymm1           # broadcast y_2[j]
    vmovupd (%rax), %ymm2               # A[j*n+i0 .. i0+3] (contiguous)
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add %r14, %rax                      # advance to next row
    add $8, %r8
    dec %rcx
    jnz .Ljloop2
    vmovupd %ymm0, (%rdx,%r10,8)        # store back x2[i0..i0+3]
    add $4, %r10
    jmp .Lblock_loop2

.Ltail2:                        # scalar handling of remaining i (n & 3 columns)
    cmp %rbx, %r10
    jae .Ldone
.Ltail_i_loop:
    vxorpd %xmm1, %xmm1, %xmm1
    lea (%r12,%r10,8), %rax
    mov %r15, %r8
    mov %rbx, %rcx
.Ljtailloop2:
    vmovsd (%rax), %xmm2                # A[j*n+i]
    vmulsd (%r8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    add %r14, %rax
    add $8, %r8
    dec %rcx
    jnz .Ljtailloop2
    vmovsd (%rdx,%r10,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%r10,8)
    inc %r10
    cmp %rbx, %r10
    jb .Ltail_i_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
