/*
    void bicg(long m, long n, const double *A, double *s, double *q,
              const double *p, const double *r)

    Computes:
        s = A^T * r   (m elements)
        q = A * p     (n elements)

    A is n x m, row-major.  For each row i:
        q[i]    = sum_j  A[i*m+j] * p[j]        (dot product, contiguous)
        s[j]   += r[i] * A[i*m+j]               (accumulated row by row)

    Uses AVX (256-bit) with a scalar tail for the remainder (m % 4).
    GNU assembler, AT&T syntax, System V AMD64 ABI.
*/

    .text
    .globl bicg
    .type bicg, @function
bicg:
    push rbx
    push r12
    push r13
    /* stack: [rsp]=rbx, [rsp+8]=r12, [rsp+16]=r13,
              [rsp+24]=return addr, [rsp+32]=r (7th argument) */

    mov r10, rdi                /* r10 = m */
    mov r11, rdi
    shl r11, 3                  /* r11 = m * 8 = row stride of A in bytes */
    mov rbx, [rsp+32]           /* rbx = r */
    /* rdi = A (current row), rsi = n (rows remaining),
       rcx = s, r8 = q, r9 = p */

    vxorpd ymm15, ymm15, ymm15  /* zero vector for initializing s */

    /* ---------- initialize s to zero (m doubles) ---------- */
    mov rax, r10
    mov r12, rcx
.Lzvec:
    cmp rax, 4
    jb .Lztail
    vmovupd [r12], ymm15
    sub rax, 4
    add r12, 32
    jmp .Lzvec
.Lztail:
    test rax, rax
    jz .Lrow
    xor r13d, r13d
.Lzt1:
    mov [r12], r13
    add r12, 8
    dec rax
    jnz .Lzt1

    /* ================= main loop over rows ================= */
.Lrow:
    /* ---------- q[i] = dot(A_row, p) ---------- */
    vxorpd ymm1, ymm1, ymm1     /* accumulator */
    mov rax, r10                /* remaining elements */
    mov r12, rdi                /* A row pointer */
    mov r13, r9                 /* p pointer */
.Lqvec:
    cmp rax, 4
    jb .Lqtail
    vmovupd ymm0, [r12]         /* A[i*m + j .. j+3] */
    vmovupd ymm2, [r13]         /* p[j .. j+3] */
    vmulpd ymm0, ymm0, ymm2
    vaddpd ymm1, ymm1, ymm0
    sub rax, 4
    add r12, 32
    add r13, 32
    jmp .Lqvec
.Lqtail:
    test rax, rax
    jz .Lqhor
.Lqt1:
    movsd xmm0, [r12]
    mulsd xmm0, [r13]
    addsd xmm1, xmm0
    add r12, 8
    add r13, 8
    dec rax
    jnz .Lqt1
.Lqhor:
    /* horizontal reduction of ymm1 -> scalar */
    vextractf128 xmm0, ymm1, $1 /* xmm0 = high lane */
    vaddpd  xmm1, xmm1, xmm0    /* combine both lanes */
    vunpckhpd xmm0, xmm1, xmm1  /* xmm0 = high element */
    vaddsd  xmm1, xmm1, xmm0    /* full sum */
    vmovsd [r8], xmm1
    add r8, 8                   /* next q element */

    /* ---------- s += r[i] * A_row ---------- */
    vmovsd xmm3, [rbx]          /* r[i] */
    add rbx, 8
    vbroadcastsd ymm3, xmm3     /* broadcast to all lanes of ymm3 */

    mov rax, r10                /* remaining elements */
    mov r12, rdi                /* A row pointer */
    mov r13, rcx                /* s pointer (reset each row) */
.Lsvec:
    cmp rax, 4
    jb .Lstail
    vmovupd ymm0, [r12]         /* A[i*m + j .. j+3] */
    vmulpd ymm0, ymm0, ymm3     /* r[i] * A_row */
    vaddpd ymm0, ymm0, [r13]    /* += s[j .. j+3] */
    vmovupd [r13], ymm0
    sub rax, 4
    add r12, 32
    add r13, 32
    jmp .Lsvec
.Lstail:
    test rax, rax
    jz .Lsdone
.Lst1:
    movsd xmm0, [r12]
    mulsd xmm0, xmm3            /* r[i] * A[i*m+j] */
    addsd xmm0, [r13]           /* += s[j] */
    movsd [r13], xmm0
    add r12, 8
    add r13, 8
    dec rax
    jnz .Lst1
.Lsdone:
    add rdi, r11                /* advance to next row of A */
    dec rsi
    jnz .Lrow

    pop r13
    pop r12
    pop rbx
    ret
    .size bicg, .-bicg
