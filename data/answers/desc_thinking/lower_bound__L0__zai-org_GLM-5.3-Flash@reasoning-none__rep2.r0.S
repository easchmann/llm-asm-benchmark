/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For every t in [0, q): idx[t] = first index i with sorted[i] >= keys[t],
 * computed with the standard binary search  lo = 0, hi = n,
 * mid = lo + (hi - lo)/2.
 *
 * System V AMD64 args:  n = %rdi   sorted = %rsi   q = %rdx
 *                       keys = %rcx                    idx = %r8
 *
 * Register use:
 *   %rdi  n            (constant)
 *   %rsi  sorted       (constant)
 *   %rcx  keys pointer (advances by 8 per query)
 *   %r8   idx pointer  (advances by 8 per query)
 *   %rbx  query counter (callee-saved, saved/restored)
 *   %rax  lo     %r10  hi     %r11  mid     %rdx  mid+1     %r9  current key
 *
 * Build:  cc -c lower_bound.S
 */
        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        .cfi_startproc
        push    %rbx                        # callee-saved register for the counter
        .cfi_def_cfa_offset     16
        .cfi_offset             %rbx, -16
        mov     %rdx, %rbx                  # rbx = q (counts down, one per query)
        test    %rbx, %rbx
        jle     .Ldone                      # (defensive) q <= 0: nothing to write

.Lquery:                                    # ---------------- one query -----------------
        mov     (%rcx), %r9                 # r9 = keys[t]
        add     $8, %rcx                    # advance keys pointer
        xor     %eax, %eax                  # lo = 0
        mov     %rdi, %r10                  # hi = n
        test    %r10, %r10
        jle     .Lstore                     # (defensive) n <= 0: result is 0

        .p2align 4
.Lsearch:                                   # ------------- binary search step -----------
        mov     %r10, %r11                  # r11 = hi
        sub     %rax, %r11                  # r11 = hi - lo      (> 0 whenever entered)
        shr     $1, %r11                    # r11 = (hi - lo) / 2
        add     %rax, %r11                  # r11 = mid = lo + (hi - lo) / 2
        lea     1(%r11), %rdx               # rdx = mid + 1      (does not touch flags)
        cmp     %r9, (%rsi,%r11,8)          # flags <- sorted[mid] - key  (signed)
        cmovl   %rdx, %rax                  # sorted[mid] <  key  ->  lo = mid + 1
        cmovge  %r11, %r10                  # sorted[mid] >= key  ->  hi = mid
        cmp     %rax, %r10                  # flags <- hi - lo
        ja      .Lsearch                    # while (lo < hi)  (both are non-negative)

.Lstore:
        mov     %rax, (%r8)                 # idx[t] = lo
        add     $8, %r8                     # advance idx pointer
        dec     %rbx
        jnz     .Lquery

.Ldone:
        pop     %rbx
        .cfi_restore            %rbx
        .cfi_def_cfa_offset     8
        ret
        .cfi_endproc
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
