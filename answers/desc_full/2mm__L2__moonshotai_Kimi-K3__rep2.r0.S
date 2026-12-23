/*
 * mm2: D = alpha * A * B * C + beta * D
 *
 *   ni = rdi, nj = rsi, nk = rdx, nl = rcx
 *   alpha = xmm0, beta = xmm1
 *   tmp = r8, A = r9
 *   B = [rsp+8], C = [rsp+16], D = [rsp+24]  (at entry)
 *
 * Strategy (per row i of the output):
 *   tmp[i,:] = sum_k alpha*A[i,k]*B[k,:]      (row accumulated in registers-wide SIMD)
 *   D[i,:]   = beta*D[i,:] + sum_j tmp[i,j]*C[j,:]
 *
 * Register map after the prologue:
 *   rbx = i, r12 = ni, rsi = nj, rdx = nk, rcx = nl,
 *   r8 = tmp, r9 = A (continuous scan pointer), r10 = B base,
 *   r11 = C base, r13 = D base, rdi = end of C matrix,
 *   rbp/r14/r15/rax = scratch, ymm8 = alpha x4, ymm9 = beta x4
 *   (%rsp) = nj & ~3, 8(%rsp) = nl & ~3
 */
    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov 56(%rsp), %r10          /* B  (stack argument) */
    mov 64(%rsp), %r11          /* C  (stack argument) */
    mov 72(%rsp), %r13          /* D  (stack argument) */
    mov %rdi, %r12              /* ni */
    sub $24, %rsp

    /* vector trip counts */
    mov %rsi, %rax
    and $-4, %rax
    mov %rax, (%rsp)            /* nj4 = nj & ~3 */
    mov %rcx, %rax
    and $-4, %rax
    mov %rax, 8(%rsp)           /* nl4 = nl & ~3 */

    /* rdi = C + nj*nl (end of one full C-matrix scan) */
    mov %rsi, %rax
    imul %rcx, %rax
    lea (%r11,%rax,8), %rdi

    vbroadcastsd %xmm0, %ymm8   /* alpha */
    vbroadcastsd %xmm1, %ymm9   /* beta  */

    xor %ebx, %ebx              /* i = 0 */
.Li_loop:
    cmp %r12, %rbx
    jae .Ldone

    /* rbp = tmp row pointer = tmp + i*nj */
    mov %rbx, %rax
    imul %rsi, %rax
    lea (%r8,%rax,8), %rbp

    /* zero tmp[i,:] */
    vxorpd %ymm0, %ymm0, %ymm0
    xor %eax, %eax
.Lzero_vec:
    cmp (%rsp), %rax
    jae .Lzero_rem
    vmovupd %ymm0, (%rbp,%rax,8)
    add $4, %rax
    jmp .Lzero_vec
.Lzero_rem:
    cmp %rsi, %rax
    jae .Lzero_done
    vmovsd %xmm0, (%rbp,%rax,8)
    inc %rax
    jmp .Lzero_rem
.Lzero_done:

    /* tmp[i,:] = sum_k alpha*A[i,k] * B[k,:] */
    mov %r10, %r14              /* B scan pointer */
    xor %r15d, %r15d            /* k = 0 */
.Lk_loop:
    cmp %rdx, %r15
    jae .Lk_done
    vmovsd (%r9), %xmm0         /* A[i,k] */
    vmulsd %xmm8, %xmm0, %xmm0  /* alpha*A[i,k] */
    vbroadcastsd %xmm0, %ymm0
    xor %eax, %eax
.Lk_vec:
    cmp (%rsp), %rax
    jae .Lk_rem
    vmovupd (%r14,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rbp,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rbp,%rax,8)
    add $4, %rax
    jmp .Lk_vec
.Lk_rem:
    cmp %rsi, %rax
    jae .Lk_next
    vmovsd (%r14,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rbp,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rbp,%rax,8)
    inc %rax
    jmp .Lk_rem
.Lk_next:
    lea (%r14,%rsi,8), %r14     /* next row of B */
    add $8, %r9                 /* next element of A row */
    inc %r15
    jmp .Lk_loop
.Lk_done:

    /* r14 = tmp row read pointer (phase 2) */
    mov %rbp, %r14
    /* rbp = D row pointer = D + i*nl */
    mov %rbx, %rax
    imul %rcx, %rax
    lea (%r13,%rax,8), %rbp

    /* D[i,:] *= beta */
    xor %eax, %eax
.Lscale_vec:
    cmp 8(%rsp), %rax
    jae .Lscale_rem
    vmovupd (%rbp,%rax,8), %ymm1
    vmulpd %ymm9, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp,%rax,8)
    add $4, %rax
    jmp .Lscale_vec
.Lscale_rem:
    cmp %rcx, %rax
    jae .Lscale_done
    vmovsd (%rbp,%rax,8), %xmm1
    vmulsd %xmm9, %xmm1, %xmm1
    vmovsd %xmm1, (%rbp,%rax,8)
    inc %rax
    jmp .Lscale_rem
.Lscale_done:

    /* D[i,:] += sum_j tmp[i,j] * C[j,:] */
    mov %r11, %r15              /* C scan pointer */
.Lj_loop:
    cmp %rdi, %r15              /* scanned all nj rows of C? */
    jae .Lj_done
    vbroadcastsd (%r14), %ymm0  /* tmp[i,j] */
    xor %eax, %eax
.Lj_vec:
    cmp 8(%rsp), %rax
    jae .Lj_rem
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rbp,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rbp,%rax,8)
    add $4, %rax
    jmp .Lj_vec
.Lj_rem:
    cmp %rcx, %rax
    jae .Lj_next
    vmovsd (%r15,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rbp,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rbp,%rax,8)
    inc %rax
    jmp .Lj_rem
.Lj_next:
    add $8, %r14                /* next tmp element */
    lea (%r15,%rcx,8), %r15     /* next row of C */
    jmp .Lj_loop
.Lj_done:

    inc %rbx
    jmp .Li_loop
.Ldone:
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
