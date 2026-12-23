# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C: n x n (row-major), A: n x m (row-major).  Lower triangle of C (j <= i) updated:
#   C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
# GNU assembler, AT&T syntax, System V ABI.  AVX only (no FMA, no AVX-512).

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push %rbx
    mov  %rsi, %rbx            # rbx = m & ~3  (vector part length)
    and  $-4, %rbx
    mov  %rdx, %r9             # r9 = C + i*n  (current output row)
    mov  %rcx, %r8             # r8 = A + i*m  (row i of A)
    xor  %edx, %edx            # rdx = i (C was already saved in r9)
.row_loop:
    cmp  %rdi, %rdx
    jge  .done
    mov  %rcx, %r10            # r10 = A + j*m (row j of A)
    xor  %r11d, %r11d          # r11 = j
.j_loop:
    cmp  %rdx, %r11
    jg   .next_row             # j > i -> row done
    # ---- dot product d = sum_k A[i][k]*A[j][k] ----
    vpxor %ymm2, %ymm2, %ymm2  # vector accumulator
    xor  %eax, %eax            # k = 0
    cmp  %rbx, %rax
    jae  .reduce
.vec_loop:
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add  $4, %rax
    cmp  %rbx, %rax
    jb   .vec_loop
.reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm2, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3     # xmm3_low = 4-lane sum
.scalar_tail:
    cmp  %rsi, %rax
    jge  .store
    vmovsd (%r8,%rax,8), %xmm4
    vmulsd (%r10,%rax,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    inc  %rax
    jmp  .scalar_tail
.store:
    vmulsd %xmm0, %xmm3, %xmm3      # alpha * d
    vmovsd (%r9,%r11,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4      # beta * C[i][j]
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%r11,8)
    inc  %r11
    lea  (%r10,%rsi,8), %r10        # next row of A
    jmp  .j_loop
.next_row:
    inc  %rdx
    lea  (%r8,%rsi,8), %r8          # A row i++
    lea  (%r9,%rdi,8), %r9          # C row i++
    jmp  .row_loop
.done:
    pop  %rbx
    vzeroupper
    ret
