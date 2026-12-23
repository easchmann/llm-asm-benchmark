# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k]*A[j][k],  for j <= i.
#
# GNU assembler, AT&T syntax, x86-64 SysV, AVX (no AVX-512, no FMA dependency).

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12                  # r12 = n
    mov     %rsi, %r13                  # r13 = m
    mov     %rdx, %r14                  # r14 = C base
    mov     %rcx, %r15                  # r15 = A base
    lea     (,%rsi,8), %rbx             # rbx = m*8 : byte stride of A rows
    lea     (,%rsi,8), %rbp             # rbp = m*8
    and     $-32, %rbp                  # rbp = (m & ~3)*8 : bytes per row handled by vector loop
    mov     %r12, %r10
    shl     $3, %r10                    # r10 = n*8 : byte stride of C rows

    mov     %r15, %r9                   # r9 = A row i base (starts at row 0)
    mov     %r14, %r11                  # r11 = C row i base (starts at row 0)
    xor     %r8, %r8                    # r8 = i

.Li_loop:
    mov     %r15, %rax                  # rax = A row j base (reset to row 0 each i)
    mov     %r11, %rdi                  # rdi = &C[i][0]
    lea     1(%r8), %rcx                # rcx = i+1 : number of j iterations

.Lj_loop:
    vxorpd  %ymm2, %ymm2, %ymm2         # accumulator = 0
    mov     %r9, %rdx                   # rdx = moving pointer into A row i

    # ---- vector part: floor(m/4) blocks of 4 doubles ----
    mov     %rbp, %rsi
    shr     $5, %rsi                    # rsi = number of 4-double blocks
    test    %rsi, %rsi
    jz      .Lafter_vec
.Lvec:
    vmovupd (%rdx), %ymm3
    vmulpd  (%rax), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $32, %rdx
    add     $32, %rax
    dec     %rsi
    jnz     .Lvec

    # reduce the 4 lanes to 2 (low lane = a0+a2, lane 1 = a1+a3),
    # done BEFORE the scalar tail, because VEX.128 vaddsd would
    # zero ymm2's upper half and destroy lanes 2/3 of the accumulator.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
.Lafter_vec:

    # ---- scalar tail: m & 3 doubles (VEX-encoded scalar ops) ----
    mov     %r13, %rsi
    and     $3, %rsi
    test    %rsi, %rsi
    jz      .Lreduce
.Lscalar:
    vmovsd  (%rdx), %xmm3
    vmulsd  (%rax), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2         # tail added into low lane
    add     $8, %rdx
    add     $8, %rax
    dec     %rsi
    jnz     .Lscalar

.Lreduce:
    # horizontal sum: low lane = (a0+a2+tail) + (a1+a3)
    vhaddpd %xmm2, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2         # alpha * dot

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    add     $8, %rdi                    # next C element in row i

    dec     %rcx
    jnz     .Lj_loop
    # rax has already advanced m*8 bytes total across the j-body,
    # i.e. rax now points at row j+1 of A — no extra fixup needed.

    add     %rbx, %r9                   # next A row i
    add     %r10, %r11                  # next C row
    inc     %r8
    cmp     %r12, %r8
    jne     .Li_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   syrk, .-syrk
