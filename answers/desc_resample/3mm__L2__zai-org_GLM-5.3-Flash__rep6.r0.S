# mm3: computes G = (A*B)*(C*D)
#   A: ni x nk, B: nk x nj  -> E = A*B  (ni x nj, scratch)
#   C: nj x nm, D: nm x nl  -> F = C*D  (nj x nl, scratch)
#   G = E*F  (ni x nl, output)
# All matrices row-major, all dimensions >= 1.
# Uses only AVX (256-bit) and SSE2 scalar instructions for the tails.

    .text
    .globl mm3
    .type mm3, @function

# ---------------------------------------------------------------------------
# Local kernel (internal helper, no external calls):
#   .Lgemm: dst[i*n + j] = sum_k a[i*p + k] * b[k*n + j]   (dst pre-zeroed)
#   Inputs: %rdi = dst, %rsi = a, %rdx = b, %r10 = nrows, %r8 = p, %r9 = n
# ---------------------------------------------------------------------------
.Lgemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %r9, %r15
    shl $3, %r15              # r15 = row stride in bytes (8*n)
    mov %r9, %r14
    shl $3, %r14
    and $-32, %r14            # r14 = byte offset where scalar tail starts

row_loop:
    mov %rdi, %r12            # r12 = current destination row
    xor %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r13, %r13            # r13 = byte column offset
    # ---- zero the destination row ----
zi_vec:
    cmp %r14, %r13
    jae zi_sca
    vmovupd %ymm0, (%r12,%r13)
    add $32, %r13
    jmp zi_vec
zi_sca:
    cmp %r15, %r13
    jae zi_done
    mov %rax, (%r12,%r13)     # 8 zero bytes == double 0.0
    add $8, %r13
    jmp zi_sca
zi_done:
    xor %r13, %r13

    # ---- vector part: columns in chunks of 4 doubles ----
chunk_loop:
    cmp %r14, %r13
    jae tail_cols
    vxorpd %ymm1, %ymm1, %ymm1     # accumulator
    mov %r8, %rbx                  # rbx = k counter (p)
    mov %rsi, %r11                 # r11 = &a[i*0] (starts this row)
    lea (%rdx,%r13), %rbp          # rbp = &b[k*n] + chunk offset
k_loop:
    vbroadcastsd (%r11), %ymm2     # broadcast a[i*p + k]
    vmovupd (%rbp), %ymm3          # load b[k*n + j .. j+3]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    add $8, %r11                   # next a element
    add %r15, %rbp                 # next b row
    dec %rbx
    jne k_loop
    vmovupd %ymm1, (%r12,%r13)
    add $32, %r13
    jmp chunk_loop

    # ---- scalar tail: remaining (n mod 4) columns ----
tail_cols:
    mov %r14, %r13
tl_loop:
    cmp %r15, %r13
    jae row_next
    vxorpd %xmm1, %xmm1, %xmm1
    mov %r8, %rbx                  # k counter
    mov %rsi, %r11
    lea (%rdx,%r13), %rbp          # &b[k*n] + column offset
tk_loop:
    movsd (%r11), %xmm2            # a[i*p + k]
    mulsd (%rbp), %xmm2            # * b[k*n + j]
    addsd %xmm2, %xmm1
    add $8, %r11
    add %r15, %rbp
    dec %rbx
    jne tk_loop
    addsd %xmm1, (%r12,%r13)
    add $8, %r13
    jmp tl_loop

row_next:
    add %r15, %rdi                 # next destination row
    lea (%rsi,%r8,8), %rsi         # a += p*8 (next row of a)
    dec %r10
    jne row_loop

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

# ---------------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
# System V: ni=%rdi nj=%rsi nk=%rdx nl=%rcx nm=%r8 E=%r9
#           stack: A B F C D G
# ---------------------------------------------------------------------------
mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r9                       # save E pointer
    push %rdi                      # ni
    push %rsi                      # nj
    push %rdx                      # nk
    push %rcx                      # nl
    push %r8                       # nm
    # stack layout after pushes:
    #   0(%rsp)=nm  8=nl 16=nk 24=nj 32=ni 40=E
    # 104(%rsp)=A 112=B 120=F 128=C 136=D 144=G

    # ---- Step 1: E = A * B   (dst: ni x nj, a: A, b: B) ----
    mov 40(%rsp), %rdi             # dst = E
    mov 104(%rsp), %rsi            # a = A
    mov 112(%rsp), %rdx            # b = B
    mov 32(%rsp), %r10             # nrows = ni
    mov 16(%rsp), %r8              # p = nk
    mov 24(%rsp), %r9              # n = nj
    call .Lgemm

    # ---- Step 2: F = C * D   (dst: nj x nl, a: C, b: D) ----
    mov 120(%rsp), %rdi            # dst = F
    mov 128(%rsp), %rsi            # a = C
    mov 136(%rsp), %rdx            # b = D
    mov 24(%rsp), %r10             # nrows = nj
    mov (%rsp), %r8                # p = nm
    mov 8(%rsp), %r9               # n = nl
    call .Lgemm

    # ---- Step 3: G = E * F   (dst: ni x nl, a: E, b: F) ----
    mov 144(%rsp), %rdi            # dst = G
    mov 40(%rsp), %rsi             # a = E
    mov 120(%rsp), %rdx            # b = F
    mov 32(%rsp), %r10             # nrows = ni
    mov 24(%rsp), %r8              # p = nj
    mov 8(%rsp), %r9               # n = nl
    call .Lgemm

    add $88, %rsp                  # discard saved E + five dimensions
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
