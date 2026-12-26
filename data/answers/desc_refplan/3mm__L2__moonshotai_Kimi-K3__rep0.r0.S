/* mm3: G = (A*B)*(C*D)
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 * All matrices row-major, element (i,j) of a c-column matrix at i*c+j.
 *
 * SysV args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 * stack on entry: 8(%rsp)=A 16=B 24=F 32=C 40=D 48=G
 * after 6 pushes: 56(%rsp)=A 64=B 72=F 80=C 88=D 96=G
 */
    .text
    .globl mm3
mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    vxorpd %ymm3, %ymm3, %ymm3        /* zero vector for row clearing */

    /* ---------- E = A * B : p=ni(rdi) r=nk(rdx) q=nj(rsi) ---------- */
    mov 64(%rsp), %r12                /* Z = B */
    mov %r9, %r13                     /* X = E, row i pointer */
    mov 56(%rsp), %r14                /* Y = A, row i pointer */
    mov %rsi, %r10
    and $-4, %r10                     /* q & -4 */
    xor %ebx, %ebx                    /* i = 0 */
.L1i:
    cmp %rdi, %rbx
    jge .L1id
    /* zero row i of X */
    xor %eax, %eax
.L1zv:
    cmp %r10, %rax
    jge .L1zs
    vmovupd %ymm3, (%r13,%rax,8)
    add $4, %rax
    jmp .L1zv
.L1zs:
    cmp %rsi, %rax
    jge .L1zd
    vmovsd %xmm3, (%r13,%rax,8)
    inc %rax
    jmp .L1zs
.L1zd:
    /* accumulate over k */
    xor %ebp, %ebp                    /* k = 0 */
    mov %r12, %r15                    /* Z row pointer */
.L1k:
    cmp %rdx, %rbp
    jge .L1kd
    vbroadcastsd (%r14,%rbp,8), %ymm0 /* Y[i][k] */
    xor %eax, %eax                    /* j = 0 */
.L1jv:
    cmp %r10, %rax
    jge .L1js
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r13,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add $4, %rax
    jmp .L1jv
.L1js:
    cmp %rsi, %rax
    jge .L1jd
    vmovsd (%r15,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r13,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    inc %rax
    jmp .L1js
.L1jd:
    inc %rbp
    lea (%r15,%rsi,8), %r15           /* next Z row (stride q=nj) */
    jmp .L1k
.L1kd:
    inc %rbx
    lea (%r13,%rsi,8), %r13           /* next X row (stride q=nj) */
    lea (%r14,%rdx,8), %r14           /* next Y row (stride r=nk) */
    jmp .L1i
.L1id:

    /* ---------- F = C * D : p=nj(rsi) r=nm(r8) q=nl(rcx) ---------- */
    mov 88(%rsp), %r12                /* Z = D */
    mov 72(%rsp), %r13                /* X = F */
    mov 80(%rsp), %r14                /* Y = C */
    mov %rcx, %r10
    and $-4, %r10
    xor %ebx, %ebx
.L2i:
    cmp %rsi, %rbx
    jge .L2id
    xor %eax, %eax
.L2zv:
    cmp %r10, %rax
    jge .L2zs
    vmovupd %ymm3, (%r13,%rax,8)
    add $4, %rax
    jmp .L2zv
.L2zs:
    cmp %rcx, %rax
    jge .L2zd
    vmovsd %xmm3, (%r13,%rax,8)
    inc %rax
    jmp .L2zs
.L2zd:
    xor %ebp, %ebp
    mov %r12, %r15
.L2k:
    cmp %r8, %rbp
    jge .L2kd
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xor %eax, %eax
.L2jv:
    cmp %r10, %rax
    jge .L2js
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r13,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add $4, %rax
    jmp .L2jv
.L2js:
    cmp %rcx, %rax
    jge .L2jd
    vmovsd (%r15,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r13,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    inc %rax
    jmp .L2js
.L2jd:
    inc %rbp
    lea (%r15,%rcx,8), %r15           /* next Z row (stride q=nl) */
    jmp .L2k
.L2kd:
    inc %rbx
    lea (%r13,%rcx,8), %r13           /* next X row (stride q=nl) */
    lea (%r14,%r8,8), %r14            /* next Y row (stride r=nm) */
    jmp .L2i
.L2id:

    /* ---------- G = E * F : p=ni(rdi) r=nj(rsi) q=nl(rcx) ---------- */
    mov 72(%rsp), %r12                /* Z = F */
    mov 96(%rsp), %r13                /* X = G */
    mov %r9, %r14                     /* Y = E */
    mov %rcx, %r10
    and $-4, %r10
    xor %ebx, %ebx
.L3i:
    cmp %rdi, %rbx
    jge .L3id
    xor %eax, %eax
.L3zv:
    cmp %r10, %rax
    jge .L3zs
    vmovupd %ymm3, (%r13,%rax,8)
    add $4, %rax
    jmp .L3zv
.L3zs:
    cmp %rcx, %rax
    jge .L3zd
    vmovsd %xmm3, (%r13,%rax,8)
    inc %rax
    jmp .L3zs
.L3zd:
    xor %ebp, %ebp
    mov %r12, %r15
.L3k:
    cmp %rsi, %rbp
    jge .L3kd
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xor %eax, %eax
.L3jv:
    cmp %r10, %rax
    jge .L3js
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r13,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add $4, %rax
    jmp .L3jv
.L3js:
    cmp %rcx, %rax
    jge .L3jd
    vmovsd (%r15,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r13,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    inc %rax
    jmp .L3js
.L3jd:
    inc %rbp
    lea (%r15,%rcx,8), %r15           /* next Z row (stride q=nl) */
    jmp .L3k
.L3kd:
    inc %rbx
    lea (%r13,%rcx,8), %r13           /* next X row (stride q=nl) */
    lea (%r14,%rsi,8), %r14           /* next Y row (stride r=nj) */
    jmp .L3i
.L3id:

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .section .note.GNU-stack,"",@progbits
