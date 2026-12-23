# void histogram(long n, const long *data, long nbins, long *hist)
# System V args: n=%rdi, data=%rsi, nbins=%rdx, hist=%rcx
    .text
    .globl histogram
    .p2align 4
histogram:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    sub     $32, %rsp                # 32-byte scratch for the ymm accumulator spill

    mov     %rdx, %rbp               # %rbp = nbins (outer loop limit)
    mov     %rsi, %r13               # %r13 = data (will become vector end)
    mov     %rsi, %r14               # %r14 = data end = data + n elements
    lea     (%r14,%rdi,8), %r14      # %r14 = data + 8*n (byte end pointer)
    and     $-4, %rdi                # %rdi = n & ~3
    lea     (%r13,%rdi,8), %r13      # %r13 = data + 8*(n & ~3) = vector end / tail start

    xor     %ebx, %ebx               # %rbx = current bin index b
    vpxor   %ymm3, %ymm3, %ymm3      # constant all-zero vector

.Lbin_loop:
    cmp     %rbp, %rbx
    jae     .Ldone

    vmovq   %rbx, %xmm0              # broadcast b into all four 64-bit lanes
    vpbroadcastq %xmm0, %ymm0
    vpxor   %ymm2, %ymm2, %ymm2      # clear per-bin 4-lane accumulator

    mov     %rsi, %r12               # %r12 = data read pointer, restart per bin
.Lvec_loop:
    cmp     %r13, %r12
    jae     .Lreduce
    vmovdqu (%r12), %ymm1            # load data[i..i+3]
    vpcmpeqq %ymm0, %ymm1, %ymm1     # all-ones where data element == b
    vpsubq  %ymm1, %ymm3, %ymm1      # 0 - mask = +1 per equal lane
    vpaddq  %ymm1, %ymm2, %ymm2      # accumulate counts per lane
    add     $32, %r12
    jmp     .Lvec_loop

.Lreduce:
    vmovdqu %ymm2, (%rsp)            # spill accumulator lanes
    xor     %eax, %eax
    add     (%rsp), %rax
    add     8(%rsp), %rax
    add     16(%rsp), %rax
    add     24(%rsp), %rax
    mov     %rax, (%rcx,%rbx,8)      # hist[b] = vector count

.Ltail:
    cmp     %r14, %r12               # handle n mod 4 leftover elements
    jae     .Lnext_bin
    mov     (%r12), %rax
    cmp     %rbx, %rax
    jne     .Ltail_skip
    incq    (%rcx,%rbx,8)
.Ltail_skip:
    add     $8, %r12
    jmp     .Ltail

.Lnext_bin:
    inc     %rbx
    jmp     .Lbin_loop

.Ldone:
    add     $32, %rsp
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
