# void prefix_sum(long n, const long *a, long *out)
# GNU assembler (GAS), AT&T syntax, x86-64 System V Linux.
# Computes out[i] = a[0] + ... + a[i] using AVX2 (4 qwords per iteration).

    .text
    .globl prefix_sum
    .p2align 4

prefix_sum:
    # SysV args: rdi = n, rsi = a, rdx = out
    #
    # Locals:
    #   [rsp]      : scalar accumulator s (memory copy for vbroadcastq)
    #   r8         : scalar accumulator s
    #   rcx        : number of 4-element blocks
    #   rdi        : remaining elements for scalar tail
    #   ymm1       : carry-in prefix sum (broadcast of s)
    sub     rsp, 16
    mov     qword ptr [rsp], 0          # s = 0
    xor     r8d, r8d                    # s = 0
    mov     rcx, rdi
    shr     rcx, 2                      # full blocks of 4
    and     rdi, 3                      # leftover elements for tail loop
    vzeroupper_not_needed:
    # carry vector = broadcast of s (= 0 initially)
    vbroadcastq ymm1, [rsp]

    # -------- main loop: 4 elements at a time --------
    test    rcx, rcx
    jz      .Ltail
    .p2align 4
.Lvec_loop:
    vmovdqu     ymm0, [rsi]             # ymm0 = a0 a1 a2 a3

    # In-lane prefix: pairs (a0, a0+a1, a2, a2+a3)
    # perm gives (a0, a0, a2, a2): dst lane0<-src0, lane1<-src0,
    #                              lane2<-src2, lane3<-src2  => imm 0xA0
    vpermq      ymm2, ymm0, 0xA0
    vpaddq      ymm3, ymm0, ymm2        # pre = (a0, a0+a1, a2, a2+a3)

    # Update scalar accumulator: s += (a0+a1) + (a2+a3)
    vpextrq     r9,  ymm3, 1            # a0+a1
    vpextrq     r10, ymm3, 3            # a2+a3
    add         r8, r9
    add         r8, r10

    # Add carry-in from previous blocks
    vpaddq      ymm3, ymm3, ymm1        # block prefix incl. previous sum
    vmovdqu     [rdx], ymm3

    # Update carry for next block
    mov         [rsp], r8
    vbroadcastq ymm1, [rsp]             # ymm1 = broadcast(s)

    add         rsi, 32
    add         rdx, 32
    dec         rcx
    jnz         .Lvec_loop

    # -------- scalar tail (0..3 elements) --------
.Ltail:
    test        rdi, rdi
    jz          .Ldone
    .p2align 4
.Ltail_loop:
    mov         r9, [rsi]
    add         r8, r9
    mov         [rdx], r8
    add         rsi, 8
    add         rdx, 8
    dec         rdi
    jnz         .Ltail_loop

.Ldone:
    add         rsp, 16
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
