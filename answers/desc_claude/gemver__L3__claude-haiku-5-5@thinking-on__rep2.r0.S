    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register use on entry (SysV):
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A,
#   rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   stack (after 6 pushes): w=56(%rsp), x=64, y=72, z=80

gemver:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx                 # rbx = n
    test %rbx, %rbx
    jle  .Ldone
    lea  -1(%rbx), %rax             # rax = n-1 (packed loops run while j < n-1)

    # ---------------------------------------------------------------
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------------
    mov  %rsi, %r12                 # r12 = current row of A
    mov  %rdx, %r13                 # r13 = &u1[i]
    mov  %r8,  %r14                 # r14 = &u2[i]
    xor  %r15, %r15                 # r15 = i
.Lp1_row:
    movsd   (%r13), %xmm2
    unpcklpd %xmm2, %xmm2           # [u1[i], u1[i]]
    movsd   (%r14), %xmm3
    unpcklpd %xmm3, %xmm3           # [u2[i], u2[i]]
    xor  %ebp, %ebp                 # rbp = j
.Lp1_vec:
    cmp  %rax, %rbp
    jae  .Lp1_sca
    movupd (%rcx,%rbp,8), %xmm4     # v1[j..j+1]
    mulpd  %xmm2, %xmm4
    movupd (%r9,%rbp,8), %xmm5      # v2[j..j+1]
    mulpd  %xmm3, %xmm5
    addpd  %xmm5, %xmm4
    movupd (%r12,%rbp,8), %xmm6
    addpd  %xmm4, %xmm6
    movupd %xmm6, (%r12,%rbp,8)
    add  $2, %rbp
    jmp  .Lp1_vec
.Lp1_sca:
    cmp  %rbx, %rbp
    jae  .Lp1_next
    movsd (%rcx,%rbp,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r9,%rbp,8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    addsd (%r12,%rbp,8), %xmm4
    movsd %xmm4, (%r12,%rbp,8)
    inc  %rbp
    jmp  .Lp1_sca
.Lp1_next:
    lea  (%r12,%rbx,8), %r12        # next row
    add  $8, %r13
    add  $8, %r14
    inc  %r15
    cmp  %rbx, %r15
    jb   .Lp1_row

    # ---------------------------------------------------------------
    # Phase 2: x[i] += beta * sum_j A[j][i]*y[j]   (loop over rows j)
    #          x[i] += z[i]
    # ---------------------------------------------------------------
    mov  64(%rsp), %r10             # r10 = x
    mov  72(%rsp), %r11             # r11 = y
    mov  %rsi, %r12                 # r12 = row j of A (starts at A)
    xor  %r15, %r15                 # r15 = j
.Lp2_row:
    movsd (%r11,%r15,8), %xmm2
    mulsd %xmm1, %xmm2              # t = beta*y[j]
    unpcklpd %xmm2, %xmm2
    xor  %ebp, %ebp                 # rbp = i
.Lp2_vec:
    cmp  %rax, %rbp
    jae  .Lp2_sca
    movupd (%r12,%rbp,8), %xmm4     # A[j][i..i+1]
    mulpd  %xmm2, %xmm4
    movupd (%r10,%rbp,8), %xmm5     # x[i..i+1]
    addpd  %xmm4, %xmm5
    movupd %xmm5, (%r10,%rbp,8)
    add  $2, %rbp
    jmp  .Lp2_vec
.Lp2_sca:
    cmp  %rbx, %rbp
    jae  .Lp2_next
    movsd (%r12,%rbp,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd (%r10,%rbp,8), %xmm4
    movsd %xmm4, (%r10,%rbp,8)
    inc  %rbp
    jmp  .Lp2_sca
.Lp2_next:
    lea  (%r12,%rbx,8), %r12
    inc  %r15
    cmp  %rbx, %r15
    jb   .Lp2_row

    mov  80(%rsp), %r14             # r14 = z
    xor  %ebp, %ebp
.Lz_vec:
    cmp  %rax, %rbp
    jae  .Lz_sca
    movupd (%r10,%rbp,8), %xmm4
    movupd (%r14,%rbp,8), %xmm5
    addpd  %xmm5, %xmm4
    movupd %xmm4, (%r10,%rbp,8)
    add  $2, %rbp
    jmp  .Lz_vec
.Lz_sca:
    cmp  %rbx, %rbp
    jae  .Lz_done
    movsd (%r10,%rbp,8), %xmm4
    addsd (%r14,%rbp,8), %xmm4
    movsd %xmm4, (%r10,%rbp,8)
    inc  %rbp
    jmp  .Lz_sca
.Lz_done:

    # ---------------------------------------------------------------
    # Phase 3: w[i] += alpha * sum_j A[i][j]*x[j]
    # ---------------------------------------------------------------
    mov  56(%rsp), %r13             # r13 = w
    mov  %rsi, %r12                 # r12 = row i of A
    xor  %r15, %r15                 # r15 = i
.Lp3_row:
    xorpd %xmm4, %xmm4              # vector accumulator
    xor  %ebp, %ebp                 # rbp = j
.Lp3_vec:
    cmp  %rax, %rbp
    jae  .Lp3_hsum
    movupd (%r12,%rbp,8), %xmm5
    movupd (%r10,%rbp,8), %xmm6
    mulpd  %xmm6, %xmm5
    addpd  %xmm5, %xmm4
    add  $2, %rbp
    jmp  .Lp3_vec
.Lp3_hsum:
    movapd   %xmm4, %xmm5
    unpckhpd %xmm5, %xmm5           # [hi, hi]
    addsd    %xmm5, %xmm4           # low lane = lo + hi
.Lp3_sca:
    cmp  %rbx, %rbp
    jae  .Lp3_store
    movsd (%r12,%rbp,8), %xmm5
    mulsd (%r10,%rbp,8), %xmm5
    addsd %xmm5, %xmm4
    inc  %rbp
    jmp  .Lp3_sca
.Lp3_store:
    mulsd %xmm0, %xmm4              # alpha * dot
    addsd (%r13,%r15,8), %xmm4
    movsd %xmm4, (%r13,%r15,8)
    lea  (%r12,%rbx,8), %r12
    inc  %r15
    cmp  %rbx, %r15
    jb   .Lp3_row

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
