.text
.align 32
.type lower_bound, @function
.globl lower_bound

/* 
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * 
 * For each key in keys[0..q-1], find the first position in sorted[0..n-1] 
 * where sorted[pos] >= key, or n if no such position exists.
 * Store results in idx[0..q-1].
 */

lower_bound:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* 
     * Arguments (System V AMD64 ABI):
     * %rdi = n (number of elements in sorted)
     * %rsi = sorted (pointer to sorted array)
     * %rdx = q (number of keys)
     * %rcx = keys (pointer to keys array)
     * %r8  = idx (pointer to output indices)
     */

    movq    %rdi, %r10        /* %r10 = n */
    movq    %rsi, %r11        /* %r11 = sorted */
    movq    %rdx, %r12        /* %r12 = q */
    movq    %rcx, %r13        /* %r13 = keys */
    movq    %r8,  %r14        /* %r14 = idx */

    testq   %r12, %r12
    jle     .Ldone            /* if q <= 0, nothing to do */

    /* Use interleaved scalar binary search for 4 keys at a time for good ILP */
    movq    %r12, %rbp        /* save q */
    subq    $3, %rbp          /* q - 3 */
    xorl    %eax, %eax        /* i = 0 */
    .p2align 4
.Linterleaved4_loop:
    /* Load 4 keys */
    movq    (%r13,%rax,8), %r8        /* key0 */
    movq    8(%r13,%rax,8), %r9       /* key1 */
    movq    16(%r13,%rax,8), %r15     /* key2 */
    movq    24(%r13,%rax,8), %rdi     /* key3 */
    
    /* Binary search for key0 */
    xorl    %ecx, %ecx        /* low0 = 0 */
    movq    %r10, %rbx        /* high0 = n */
.Lbs0:
    cmpq    %rbx, %rcx
    jge     .Lbs0_done
    leaq    (%rcx,%rbx), %rdx
    shrq    $1, %rdx          /* mid0 */
    movq    (%r11,%rdx,8), %rsi
    cmpq    %r8, %rsi
    cmovge  %rdx, %rbx        /* if sorted[mid] >= key: high = mid */
    cmovl   %rdx, %rcx        /* else: low = mid + 1 */
    leaq    1(%rdx), %rcx
    jmp     .Lbs0
.Lbs0_done:
    movq    %rcx, (%r14,%rax,8)  /* idx[0] = low0 */
    
    /* Binary search for key1 */
    xorl    %ecx, %ecx        /* low1 = 0 */
    movq    %r10, %rbx        /* high1 = n */
.Lbs1:
    cmpq    %rbx, %rcx
    jge     .Lbs1_done
    leaq    (%rcx,%rbx), %rdx
    shrq    $1, %rdx          /* mid1 */
    movq    (%r11,%rdx,8), %rsi
    cmpq    %r9, %rsi
    cmovge  %rdx, %rbx
    cmovl   %rdx, %rcx
    leaq    1(%rdx), %rcx
    jmp     .Lbs1
.Lbs1_done:
    movq    %rcx, 8(%r14,%rax,8)  /* idx[1] = low1 */
    
    /* Binary search for key2 */
    xorl    %ecx, %ecx        /* low2 = 0 */
    movq    %r10, %rbx        /* high2 = n */
.Lbs2:
    cmpq    %rbx, %rcx
    jge     .Lbs2_done
    leaq    (%rcx,%rbx), %rdx
    shrq    $1, %rdx          /* mid2 */
    movq    (%r11,%rdx,8), %rsi
    cmpq    %r15, %rsi
    cmovge  %rdx, %rbx
    cmovl   %rdx, %rcx
    leaq    1(%rdx), %rcx
    jmp     .Lbs2
.Lbs2_done:
    movq    %rcx, 16(%r14,%rax,8)  /* idx[2] = low2 */
    
    /* Binary search for key3 */
    xorl    %ecx, %ecx        /* low3 = 0 */
    movq    %r10, %rbx        /* high3 = n */
.Lbs3:
    cmpq    %rbx, %rcx
    jge     .Lbs3_done
    leaq    (%rcx,%rbx), %rdx
    shrq    $1, %rdx          /* mid3 */
    movq    (%r11,%rdx,8), %rsi
    cmpq    %rdi, %rsi
    cmovge  %rdx, %rbx
    cmovl   %rdx, %rcx
    leaq    1(%rdx), %rcx
    jmp     .Lbs3
.Lbs3_done:
    movq    %rcx, 24(%r14,%rax,8)  /* idx[3] = low3 */
    
    addq    $4, %rax
    cmpq    %rbp, %rax
    jl      .Linterleaved4_loop
    
    /* Handle remaining 0-3 keys */
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      .Ldone
    movq    %rax, %r8         /* save i */
    
.Lscalar_remainder:
    movq    (%r13,%rax,8), %r9        /* key */
    xorl    %ecx, %ecx                /* low = 0 */
    movq    %r10, %rbx                /* high = n */
.Lbs_rem:
    cmpq    %rbx, %rcx
    jge     .Lbs_rem_done
    leaq    (%rcx,%rbx), %rdx
    shrq    $1, %rdx                  /* mid */
    movq    (%r11,%rdx,8), %rsi
    cmpq    %r9, %rsi
    cmovge  %rdx, %rbx
    cmovl   %rdx, %rcx
    leaq    1(%rdx), %rcx
    jmp     .Lbs_rem
.Lbs_rem_done:
    movq    %rcx, (%r14,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .Lscalar_remainder

.Ldone:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
