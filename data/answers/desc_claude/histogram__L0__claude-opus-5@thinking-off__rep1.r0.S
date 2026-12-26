    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Strategy:
#   1. Zero hist with 32-byte AVX stores (falling back to 8-byte stores).
#   2. Accumulate using 4 independent partial histograms when nbins is
#      small enough to allocate them on the stack cheaply; otherwise do a
#      simple unrolled scalar loop.  Four partial tables break the
#      store-forwarding dependency chain that otherwise limits throughput
#      to one increment per ~5 cycles on repeated indices.

histogram:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rbp                 # frame anchor (rbp callee-saved)

    mov     %rdi, %r8                  # r8  = n
    mov     %rsi, %r9                  # r9  = data
    mov     %rdx, %r10                 # r10 = nbins
    mov     %rcx, %r11                 # r11 = hist

# ---------------- zero the output histogram ----------------
    vpxor   %xmm0, %xmm0, %xmm0
    xor     %rax, %rax                 # b = 0
    mov     %r10, %rdi
    and     $-4, %rdi                  # nbins & ~3
    jmp     .Lz4_test
.Lz4_body:
    vmovdqu %ymm0, (%r11,%rax,8)
    add     $4, %rax
.Lz4_test:
    cmp     %rdi, %rax
    jl      .Lz4_body

    jmp     .Lz1_test
.Lz1_body:
    movq    $0, (%r11,%rax,8)
    add     $1, %rax
.Lz1_test:
    cmp     %r10, %rax
    jl      .Lz1_body

# ---------------- choose accumulation strategy ----------------
    test    %r8, %r8
    jle     .Ldone

    # Use 4 private tables only if 3*nbins*8 bytes fit in a modest
    # stack allocation (nbins <= 4096 -> 96 KiB).  Otherwise go scalar.
    cmp     $4096, %r10
    jg      .Lscalar_only

    # Need n large enough for the extra merge pass to pay off.
    cmp     $64, %r8
    jl      .Lscalar_only

# ---- allocate and zero 3 extra tables on the stack ----
    mov     %r10, %rax
    shl     $3, %rax                   # bytes per table
    lea     (%rax,%rax,2), %rdi        # 3 * bytes
    add     $64, %rdi
    and     $-64, %rdi
    sub     %rdi, %rsp
    and     $-64, %rsp
    mov     %rsp, %r12                 # table1
    lea     (%r12,%rax), %r13          # table2
    lea     (%r13,%rax), %r14          # table3

    # zero the three tables (3*nbins qwords, contiguous)
    mov     %r10, %rcx
    lea     (%rcx,%rcx,2), %rcx        # 3*nbins qwords
    xor     %rax, %rax
    mov     %rcx, %rdi
    and     $-4, %rdi
    jmp     .Lzt4_test
.Lzt4_body:
    vmovdqu %ymm0, (%r12,%rax,8)
    add     $4, %rax
.Lzt4_test:
    cmp     %rdi, %rax
    jl      .Lzt4_body
    jmp     .Lzt1_test
.Lzt1_body:
    movq    $0, (%r12,%rax,8)
    add     $1, %rax
.Lzt1_test:
    cmp     %rcx, %rax
    jl      .Lzt1_body

# ---- main loop: 4 elements per iteration into 4 private tables ----
    xor     %rsi, %rsi                 # i = 0
    mov     %r8, %r15
    and     $-4, %r15                  # n & ~3

    test    %r15, %r15
    jle     .Lmerge_tail
.Lmain4:
    mov     (%r9,%rsi,8), %rax
    mov     8(%r9,%rsi,8), %rbx
    mov     16(%r9,%rsi,8), %rcx
    mov     24(%r9,%rsi,8), %rdx
    incq    (%r11,%rax,8)
    incq    (%r12,%rbx,8)
    incq    (%r13,%rcx,8)
    incq    (%r14,%rdx,8)
    add     $4, %rsi
    cmp     %r15, %rsi
    jl      .Lmain4

.Lmerge_tail:
    # leftover elements into table 0 (the real output)
    jmp     .Ltail_test
.Ltail_body:
    mov     (%r9,%rsi,8), %rax
    incq    (%r11,%rax,8)
    add     $1, %rsi
.Ltail_test:
    cmp     %r8, %rsi
    jl      .Ltail_body

# ---- merge: hist[b] += t1[b] + t2[b] + t3[b] ----
    xor     %rax, %rax
    mov     %r10, %rdi
    and     $-4, %rdi
    jmp     .Lm4_test
.Lm4_body:
    vmovdqu (%r11,%rax,8), %ymm1
    vmovdqu (%r12,%rax,8), %ymm2
    vmovdqu (%r13,%rax,8), %ymm3
    vmovdqu (%r14,%rax,8), %ymm4
    vpaddq  %ymm2, %ymm1, %ymm1
    vpaddq  %ymm4, %ymm3, %ymm3
    vpaddq  %ymm3, %ymm1, %ymm1
    vmovdqu %ymm1, (%r11,%rax,8)
    add     $4, %rax
.Lm4_test:
    cmp     %rdi, %rax
    jl      .Lm4_body

    jmp     .Lm1_test
.Lm1_body:
    mov     (%r12,%rax,8), %rbx
    add     (%r13,%rax,8), %rbx
    add     (%r14,%rax,8), %rbx
    add     %rbx, (%r11,%rax,8)
    add     $1, %rax
.Lm1_test:
    cmp     %r10, %rax
    jl      .Lm1_body

    jmp     .Ldone

# ---------------- plain unrolled scalar accumulation ----------------
.Lscalar_only:
    xor     %rsi, %rsi
    mov     %r8, %r15
    and     $-4, %r15
    test    %r15, %r15
    jle     .Ls1_test
.Ls4_body:
    mov     (%r9,%rsi,8), %rax
    mov     8(%r9,%rsi,8), %rbx
    mov     16(%r9,%rsi,8), %rcx
    mov     24(%r9,%rsi,8), %rdx
    incq    (%r11,%rax,8)
    incq    (%r11,%rbx,8)
    incq    (%r11,%rcx,8)
    incq    (%r11,%rdx,8)
    add     $4, %rsi
    cmp     %r15, %rsi
    jl      .Ls4_body
    jmp     .Ls1_test
.Ls1_body:
    mov     (%r9,%rsi,8), %rax
    incq    (%r11,%rax,8)
    add     $1, %rsi
.Ls1_test:
    cmp     %r8, %rsi
    jl      .Ls1_body

.Ldone:
    vzeroupper
    mov     %rbp, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
