# x86-64 (System V) implementation of lower_bound over an array of long.
#
#   void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
#
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Strategy: branchless "halving" binary search
#     len = n; base = 0;
#     while (len > 1) {
#         half = len >> 1;
#         if (sorted[base + half] < key) base += half;
#         len -= half;              /* len = ceil(len/2) */
#     }
#     if (sorted[base] < key) ++base;
#     idx[t] = base;
# Four keys are processed simultaneously (four independent search chains),
# interleaved to hide the load/compute latency of the dependent search chain.
# Remaining 0..3 keys are handled by a scalar version of the same loop.

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $16, %rsp

        mov     %rdi, (%rsp)          # stack[0] = n
        test    %rdi, %rdi
        jz      .Lzero                # safety: n == 0 -> all answers are 0

        mov     %rsi, %r13            # r13 = sorted
        mov     %rcx, %r14            # r14 = keys
        mov     %r8,  %r15            # r15 = idx

        mov     %rdx, %rax
        and     $3, %rax              # tail = q & 3
        mov     %rax, 8(%rsp)         # stack[1] = tail count
        shr     $2, %rdx              # full 4-key groups = q >> 2
        mov     %rdx, %r12            # r12 = groups remaining
        test    %r12, %r12
        jz      .Ltail

        .p2align 4
.Lgroup:
        mov     (%rsp), %rdx          # rdx = len = n
        mov     (%r14), %rsi          # key0
        mov     8(%r14), %rcx         # key1
        mov     16(%r14), %r8         # key2
        mov     24(%r14), %r10        # key3
        xor     %edi, %edi            # base0 = 0
        xor     %eax, %eax            # base1 = 0
        xor     %r9d, %r9d            # base2 = 0
        xor     %r11d, %r11d          # base3 = 0
        cmp     $2, %rdx
        jb      .Lgroup_finish

.Lsearch4:
        mov     %rdx, %rbx
        shr     %rbx                  # half = len / 2
        sub     %rbx, %rdx            # len = len - half = ceil(len / 2)

        lea     (%rdi,%rbx), %rbp     # mid0
        cmp     %rsi, (%r13,%rbp,8)   # sorted[mid0] - key0
        cmovl   %rbp, %rdi            # base0 = mid0 if sorted[mid0] < key0

        lea     (%rax,%rbx), %rbp
        cmp     %rcx, (%r13,%rbp,8)
        cmovl   %rbp, %rax

        lea     (%r9,%rbx), %rbp
        cmp     %r8, (%r13,%rbp,8)
        cmovl   %rbp, %r9

        lea     (%r11,%rbx), %rbp
        cmp     %r10, (%r13,%rbp,8)
        cmovl   %rbp, %r11

        cmp     $2, %rdx
        jae     .Lsearch4

.Lgroup_finish:
        # final refinement: base += (sorted[base] < key)
        lea     1(%rdi), %rbp
        cmp     %rsi, (%r13,%rdi,8)
        cmovl   %rbp, %rdi

        lea     1(%rax), %rbp
        cmp     %rcx, (%r13,%rax,8)
        cmovl   %rbp, %rax

        lea     1(%r9), %rbp
        cmp     %r8, (%r13,%r9,8)
        cmovl   %rbp, %r9

        lea     1(%r11), %rbp
        cmp     %r10, (%r13,%r11,8)
        cmovl   %rbp, %r11

        mov     %rdi, (%r15)
        mov     %rax, 8(%r15)
        mov     %r9,  16(%r15)
        mov     %r11, 24(%r15)
        add     $32, %r14
        add     $32, %r15
        dec     %r12
        jnz     .Lgroup

.Ltail:
        mov     8(%rsp), %rbp         # remaining 0..3 keys
        test    %rbp, %rbp
        jz      .Lreturn

.Ltail_loop:
        mov     (%r14), %rax          # key
        xor     %ecx, %ecx            # base = 0
        mov     (%rsp), %rdx          # len = n
        cmp     $2, %rdx
        jb      .Ltail_finish

.Lsearch1:
        mov     %rdx, %rbx
        shr     %rbx                  # half = len / 2
        sub     %rbx, %rdx            # len = ceil(len / 2)
        lea     (%rcx,%rbx), %rsi     # mid
        cmp     %rax, (%r13,%rsi,8)   # sorted[mid] - key
        cmovl   %rsi, %rcx            # base = mid if sorted[mid] < key
        cmp     $2, %rdx
        jae     .Lsearch1

.Ltail_finish:
        lea     1(%rcx), %rsi
        cmp     %rax, (%r13,%rcx,8)
        cmovl   %rsi, %rcx
        mov     %rcx, (%r15)
        add     $8, %r14
        add     $8, %r15
        dec     %rbp
        jnz     .Ltail_loop
        jmp     .Lreturn

.Lzero:                               # n == 0: lower_bound is 0 for every key
        test    %rdx, %rdx
        jz      .Lreturn
        xor     %eax, %eax
.Lzero_loop:
        mov     %rax, (%r8)
        add     $8, %r8
        dec     %rdx
        jnz     .Lzero_loop

.Lreturn:
        add     $16, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
