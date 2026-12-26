# void trmv(long n, const double *L, const double *x, double *y)
# y = L x, L lower triangular (row-major), only j <= i entries are valid.
#
# System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
#
# For each row i:  y[i] = sum_{j=0..i} L[i,j] * x[j]
# Row i of L starts at index i*n, but every row's valid fragment starts at
# column 0, so two pointers starting at the arrays' bases march forward
# together: one through the L row fragment, one through x.
#
# Registers:
#   rbx = x base                    (callee-saved, persistent)
#   r12 = y base                    (callee-saved, persistent)
#   r13 = pointer to current row of L   (callee-saved, advanced by n*8/row)
#   r14 = n                         (callee-saved, row loop bound)
# Scratch per row:
#   r10 = row index i (also y[] scale)
#   r9  = m = i+1 (elements to process)
#   rcx = SIMD block count / tail count
#   rdi = L element pointer, rsi = x element pointer
#   r11 = scratch (row stride in bytes)
#   ymm0 = SIMD accumulator (4 partial sums), xmm4 = scalar tail accumulator

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        # entry rsp % 16 == 8 -> four pushes make it 8, sub 8 restores 16
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        sub     $8, %rsp

        mov     %rsi, %r13              # r13 = L base (current row start)
        mov     %rdx, %rbx              # rbx = x base
        mov     %rcx, %r12              # r12 = y base
        mov     %rdi, %r14              # r14 = n
        xor     %r10d, %r10d            # i = 0

.Lrow:
        lea     1(%r10), %r9            # r9 = m = i + 1
        mov     %r9, %rcx
        shr     $2, %rcx                # rcx = number of full 4-element blocks
        mov     %r13, %rdi              # rdi = &L[i][0]
        mov     %rbx, %rsi              # rsi = &x[0]
        vxorpd  %ymm0, %ymm0, %ymm0     # zero SIMD accumulator
        vxorpd  %ymm4, %ymm4, %ymm4     # zero scalar tail accumulator

        # --- SIMD inner loop: 4 doubles per iteration ---
        test    %rcx, %rcx
        jz      .Ltail
.Lsimd_loop:
        vmovupd (%rdi), %ymm1           # L fragment (unaligned)
        vmovupd (%rsi), %ymm2           # x fragment (unaligned)
        vfmadd231pd %ymm2, %ymm1, %ymm0 # ymm0 += ymm1 * ymm2
        add     $32, %rdi
        add     $32, %rsi
        dec     %rcx
        jnz     .Lsimd_loop

        # --- horizontal reduction of the 4 lanes into xmm0[0] ---
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = [a2, a3]
        vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [a0+a2, a1+a3]
        vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = total of all four lanes
        # (if there were zero blocks, xmm0 was zeroed above, so this is uniform)

        # --- scalar tail: remaining m & 3 elements ---
.Ltail:
        mov     %r9, %rcx
        and     $3, %ecx                # rcx = m mod 4
.Ltail_loop:
        test    %rcx, %rcx
        jz      .Lstore
        vmovsd  (%rdi), %xmm2
        vfmadd231sd (%rsi), %xmm2, %xmm4
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Ltail_loop

        # --- store y[i] ---
.Lstore:
        vaddsd  %xmm0, %xmm4, %xmm4     # tail sum if row had tail, else xmm4=0+partial
        vmovsd  %xmm4, (%r12,%r10,8)    # y[i]

        # --- advance to next row ---
        mov     %r14, %r11
        shl     $3, %r11                # r11 = n * 8 bytes
        add     %r11, %r13              # r13 -> start of row i+1
        inc     %r10
        cmp     %r14, %r10
        jb      .Lrow                   # i < n ?

        vzeroupper
        add     $8, %rsp
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   trmv, .-trmv
