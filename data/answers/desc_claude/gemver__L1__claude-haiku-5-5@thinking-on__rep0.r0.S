/* gemver: x86-64 GNU as, AT&T syntax, System V ABI.
 * Uses SSE2 only (packed doubles with unaligned loads, scalar tails).
 *
 * Arguments on entry:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
 *   r8 = u2, r9 = v2, 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
 *
 * Frame after prologue (6 pushes + 16 bytes local):
 *   0(%rsp)=alpha, 8(%rsp)=beta
 *   72(%rsp)=w, 80(%rsp)=x, 88(%rsp)=y, 96(%rsp)=z
 */

    .text
    .globl gemver
    .type  gemver, @function

gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $16, %rsp

    movsd %xmm0, 0(%rsp)        # alpha
    movsd %xmm1, 8(%rsp)        # beta

    mov  %rdi, %rbx             # rbx = n
    mov  %rsi, %r12             # r12 = A
    mov  %rdx, %r13             # r13 = u1
    mov  %rcx, %r14             # r14 = v1
    mov  %r8,  %r15             # r15 = u2
    mov  %r9,  %rbp             # rbp = v2

    mov  %rbx, %r8
    and  $-2, %r8               # r8 = n & ~1 (packed bound)

    /* ---------- Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---------- */
    xor  %rax, %rax             # i = 0
.Lrow1:
    cmp  %rbx, %rax
    jge  .Lrow1_done

    movsd (%r13,%rax,8), %xmm2  # u1[i]
    unpcklpd %xmm2, %xmm2       # broadcast
    movsd (%r15,%rax,8), %xmm3  # u2[i]
    unpcklpd %xmm3, %xmm3       # broadcast

    mov  %rax, %rdx
    imul %rbx, %rdx
    lea  (%r12,%rdx,8), %rdi    # row i of A

    xor  %rsi, %rsi             # j = 0
.Lj1:
    cmp  %r8, %rsi
    jge  .Lj1_tail
    movupd (%r14,%rsi,8), %xmm4 # v1[j..j+1]
    movupd (%rbp,%rsi,8), %xmm5 # v2[j..j+1]
    movupd (%rdi,%rsi,8), %xmm6 # A[i][j..j+1]
    mulpd  %xmm2, %xmm4
    addpd  %xmm4, %xmm6
    mulpd  %xmm3, %xmm5
    addpd  %xmm5, %xmm6
    movupd %xmm6, (%rdi,%rsi,8)
    add  $2, %rsi
    jmp  .Lj1
.Lj1_tail:
    cmp  %rbx, %rsi
    jge  .Lj1_done
    movsd (%r14,%rsi,8), %xmm4
    movsd (%rbp,%rsi,8), %xmm5
    movsd (%rdi,%rsi,8), %xmm6
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm6
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, (%rdi,%rsi,8)
    inc  %rsi
    jmp  .Lj1_tail
.Lj1_done:
    inc  %rax
    jmp  .Lrow1
.Lrow1_done:

    /* ---------- Phase 2: x[i] += beta * sum_j A[j][i]*y[j] ----------
     * Done as: for each row j, x[:] += A[j][:] * (beta*y[j]).
     * Row j is contiguous, so this is cache friendly. */
    mov  80(%rsp), %r11         # r11 = x
    mov  88(%rsp), %r10         # r10 = y
    movsd 8(%rsp), %xmm1       # beta

    xor  %rax, %rax             # j = 0
.Lrow2:
    cmp  %rbx, %rax
    jge  .Lrow2_done

    movsd (%r10,%rax,8), %xmm2  # y[j]
    mulsd %xmm1, %xmm2          # beta*y[j]
    unpcklpd %xmm2, %xmm2       # broadcast

    mov  %rax, %rdx
    imul %rbx, %rdx
    lea  (%r12,%rdx,8), %rdi    # row j of A

    xor  %rsi, %rsi             # i = 0
.Lcol2:
    cmp  %r8, %rsi
    jge  .Lcol2_tail
    movupd (%rdi,%rsi,8), %xmm6 # A[j][i..i+1]
    mulpd  %xmm2, %xmm6
    movupd (%r11,%rsi,8), %xmm7 # x[i..i+1]
    addpd  %xmm6, %xmm7
    movupd %xmm7, (%r11,%rsi,8)
    add  $2, %rsi
    jmp  .Lcol2
.Lcol2_tail:
    cmp  %rbx, %rsi
    jge  .Lcol2_done
    movsd (%rdi,%rsi,8), %xmm6
    mulsd %xmm2, %xmm6
    movsd (%r11,%rsi,8), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, (%r11,%rsi,8)
    inc  %rsi
    jmp  .Lcol2_tail
.Lcol2_done:
    inc  %rax
    jmp  .Lrow2
.Lrow2_done:

    /* ---------- Phase 3: x[i] += z[i] ---------- */
    mov  96(%rsp), %r9          # r9 = z
    xor  %rax, %rax
.Lrow3:
    cmp  %rbx, %rax
    jge  .Lrow3_done
    movsd (%r11,%rax,8), %xmm2
    addsd (%r9,%rax,8), %xmm2
    movsd %xmm2, (%r11,%rax,8)
    inc  %rax
    jmp  .Lrow3
.Lrow3_done:

    /* ---------- Phase 4: w[i] += alpha * sum_j A[i][j]*x[j] ---------- */
    mov  72(%rsp), %r10         # r10 = w
    xor  %rax, %rax             # i = 0
.Lrow4:
    cmp  %rbx, %rax
    jge  .Lrow4_done

    mov  %rax, %rdx
    imul %rbx, %rdx
    lea  (%r12,%rdx,8), %rdi    # row i of A

    xorpd %xmm4, %xmm4          # packed accumulator
    xor  %rsi, %rsi             # j = 0
.Lk4:
    cmp  %r8, %rsi
    jge  .Lk4_tail
    movupd (%rdi,%rsi,8), %xmm5 # A[i][j..j+1]
    movupd (%r11,%rsi,8), %xmm6 # x[j..j+1]
    mulpd  %xmm6, %xmm5
    addpd  %xmm5, %xmm4
    add  $2, %rsi
    jmp  .Lk4
.Lk4_tail:
    cmp  %rbx, %rsi
    jge  .Lk4_reduce
    movsd (%rdi,%rsi,8), %xmm5
    movsd (%r11,%rsi,8), %xmm6
    mulsd  %xmm6, %xmm5
    addsd  %xmm5, %xmm4
    inc  %rsi
    jmp  .Lk4_tail
.Lk4_reduce:
    movapd %xmm4, %xmm5
    unpckhpd %xmm5, %xmm5       # high lane -> low lane
    addsd  %xmm5, %xmm4         # xmm4 low = sum
    mulsd  0(%rsp), %xmm4       # * alpha
    addsd  (%r10,%rax,8), %xmm4 # + w[i]
    movsd  %xmm4, (%r10,%rax,8)
    inc  %rax
    jmp  .Lrow4
.Lrow4_done:

    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
