# void histogram(long n, const long *data, long nbins, long *hist)
# Args (System V): n=rdi, data=rsi, nbins=rdx, hist=rcx
    .text
    .globl histogram
    .p2align 4
histogram:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    sub     rsp, 32                  # 32-byte unaligned scratch for ymm spill

    mov     rbp, rdx                 # rbp = nbins (outer loop limit)
    mov     r13, rsi                 # r13 = data
    mov     r14, rsi
    lea     r14, [r14 + rdi*8]       # r14 = data + n (byte end pointer)
    and     rdi, -4                  # rdi = n & ~3
    lea     r13, [r13 + rdi*8]       # r13 = data + 8*(n & ~3) = vector end / tail start

    xor     ebx, ebx                 # rbx = current bin index b
    vpxor   ymm3, ymm3, ymm3         # zero vector, constant

.Lbin_loop:
    cmp     rbx, rbp
    jae     .Ldone

    vmovq   xmm0, rbx                # broadcast b into all 4 lanes
    vpbroadcastq ymm0, xmm0
    vpxor   ymm2, ymm2, ymm2         # clear per-bin 4-lane accumulator

    mov     r12, rsi                 # r12 = data read pointer, restart per bin
.Lvec_loop:
    cmp     r12, r13
    jae     .Lreduce
    vmovdqu ymm1, [r12]              # load data[i..i+3]
    vpcmpeqq ymm1, ymm1, ymm0       # all-ones where data element == b
    vpsubq  ymm1, ymm3, ymm1        # 0 - mask = +1 per equal lane
    vpaddq  ymm2, ymm2, ymm1        # accumulate counts per lane
    add     r12, 32
    jmp     .Lvec_loop

.Lreduce:
    vmovdqu [rsp], ymm2             # spill accumulator lanes
    xor     eax, eax
    add     rax, [rsp]
    add     rax, [rsp + 8]
    add     rax, [rsp + 16]
    add     rax, [rsp + 24]
    mov     [rcx + rbx*8], rax       # hist[b] = vector count

.Ltail:
    cmp     r12, r14                 # handle n mod 4 leftover elements
    jae     .Lnext_bin
    mov     rax, [r12]
    cmp     rax, rbx
    jne     .Ltail_skip
    inc     qword ptr [rcx + rbx*8]
.Ltail_skip:
    add     r12, 8
    jmp     .Ltail

.Lnext_bin:
    inc     rbx
    jmp     .Lbin_loop

.Ldone:
    add     rsp, 32
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret
