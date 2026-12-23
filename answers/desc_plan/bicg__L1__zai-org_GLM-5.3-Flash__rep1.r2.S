# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r (7th arg) on stack
# A[i*m + j] is element (i, j), row-major
# q[i] = sum_j A[i][j]*p[j];  s[j] += r[i]*A[i][j] for every row i

    .text
    .globl bicg
    .type bicg, @function
bicg:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  16(%rbp), %r14            # r14 = r pointer (advanced 8 bytes per row)
    mov  %r8, %r13                 # r13 = q pointer (advanced 8 bytes per row)
    mov  %rdx, %r15                # r15 = A base pointer (advanced one row per iter)
    mov  %rdi, %rbx
    shl  $3, %rbx                  # rbx = row stride in bytes = 8*m

    # ---- zero s completely ----
    xor  %eax, %eax                # rax = byte offset into s
    mov  %rdi, %rdx
    and  $-4, %edx                 # 4*floor(m/4)
    shl  $3, %rdx                  # rdx = 32*V bytes, V = floor(m/4)
    vxorpd %ymm8, %ymm8, %ymm8
    xor  %r12d, %r12d              # zero scalar pattern for tail
.Lzero_vec:
    cmp  %rdx, %rax
    jae  .Lzero_tail
    vmovupd %ymm8, (%rcx,%rax)
    add  $32, %rax
    jmp  .Lzero_vec
.Lzero_tail:
    cmp  %rbx, %rax                # until 8*m bytes written
    jae  .Lzero_done
    mov  %r12, (%rcx,%rax)
    add  $8, %rax
    jmp  .Lzero_tail
.Lzero_done:

    # ---- main loop over rows ----
.Louter:
    vbroadcastsd (%r14), %ymm6     # ymm6 = r[i] in all lanes
    vxorpd %ymm0, %ymm0, %ymm0     # dot-product accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %xmm9, %xmm9, %xmm9     # scalar-tail dot accumulator
    xor  %eax, %eax                # rax = byte offset within row
    mov  %rdi, %rdx
    shr  $2, %rdx                  # rdx = V = floor(m/4)
    mov  %rdx, %r12
    and  $-4, %r12d                # 4*(V/4)
    shl  $5, %r12                  # level-1 bound = 128*(V/4) bytes
    shl  $5, %rdx                  # level-2 bound = 32*V bytes

    # level 1: 16 doubles per iteration, round-robin accumulators
.Lmain_vec:
    cmp  %r12, %rax
    jae  .Lleftover
    vmovupd (%r15,%rax), %ymm4
    vmulpd  (%r9,%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm4, %ymm7
    vaddpd  (%rcx,%rax), %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax)
    add  $32, %rax
    vmovupd (%r15,%rax), %ymm4
    vmulpd  (%r9,%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm4, %ymm7
    vaddpd  (%rcx,%rax), %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax)
    add  $32, %rax
    vmovupd (%r15,%rax), %ymm4
    vmulpd  (%r9,%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm6, %ymm4, %ymm7
    vaddpd  (%rcx,%rax), %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax)
    add  $32, %rax
    vmovupd (%r15,%rax), %ymm4
    vmulpd  (%r9,%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm6, %ymm4, %ymm7
    vaddpd  (%rcx,%rax), %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax)
    add  $32, %rax
    cmp  %r12, %rax
    jb   .Lmain_vec

    # level 2: remaining full 4-double chunks (0 iterations if V mod 4 == 0)
.Lleftover:
    cmp  %rdx, %rax
    jae  .Ltail
    vmovupd (%r15,%rax), %ymm4
    vmulpd  (%r9,%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm6, %ymm4, %ymm7
    vaddpd  (%rcx,%rax), %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax)
    add  $32, %rax
    jmp  .Lleftover

    # scalar tail: last m mod 4 elements of the row (0-3 elements)
.Ltail:
    cmp  %rbx, %rax
    jae  .Lrow_done
    movsd (%r15,%rax), %xmm4       # A[i][j]
    mulsd (%r9,%rax), %xmm4        # A[i][j]*p[j]
    addsd %xmm4, %xmm9             # accumulate dot product
    movsd (%r15,%rax), %xmm5       # reload A[i][j]
    mulsd %xmm6, %xmm5             # r[i]*A[i][j] (low lane of ymm6 = r[i])
    addsd (%rcx,%rax), %xmm5       # + s[j]
    movsd %xmm5, (%rcx,%rax)       # s[j] = result
    add  $8, %rax
    jmp  .Ltail

    # row done: horizontal sum of dot product, store q[i]
.Lrow_done:
    vaddpd %ymm1, %ymm0, %ymm0     # ymm0 = [l0, l1, l0', l1']
    vaddpd %ymm3, %ymm2, %ymm2     # ymm2 = [l2, l3, l2', l3']
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = high half of ymm0
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [l0+l0', l1+l1']
    vextractf128 $1, %ymm2, %xmm1  # xmm1 = high half of ymm2
    vaddpd %xmm1, %xmm2, %xmm2     # xmm2 = [l2+l2', l3+l3']
    vaddpd %xmm2, %xmm0, %xmm0     # xmm0 = [S0, S1]
    vunpckhpd %xmm0, %xmm0, %xmm1  # xmm1 = [S1, S1]
    vaddsd %xmm1, %xmm0, %xmm0     # xmm0 low = total dot product
    vaddsd %xmm9, %xmm0, %xmm0     # add scalar-tail contributions
    vmovsd %xmm0, (%r13)           # q[i]
    add  %rbx, %r15                # A advances one row
    add  $8, %r13                  # next q element
    add  $8, %r14                  # next r element
    dec  %rsi
    jnz  .Louter

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size bicg, .-bicg
