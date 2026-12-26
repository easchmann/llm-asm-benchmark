/* bicg.S - BiCG kernel: s = A^T * r, q = A * p */
    .text
    .globl bicg
    .type bicg, @function

bicg:
    /* Load r from stack (7th argument) */
    movq    8(%rsp), %r10

    /* Save rdi (m) and rsi (n) temporarily in callee-saved? 
       We used no callee-saved, but m and n may be needed later.
       We'll use rbx and rbp if needed, but plan says only caller-saved.
       So we keep m in rdi and n in rsi and use them, 
       but we modify rdx, rcx, r8, r9, r10, rax, r11.
       The only caller-saved that are needed later are rdi (m) and rsi (n),
       but we also need to keep the pointer to A, s, q, p, r.
       We can move them to other regs but plan says only caller-saved, 
       so we must keep them; however, we may overwrite them in loops.
       To be safe, we can move A, s, q, p, r to other available regs.
       But allowed to use only caller-saved, so we can use r11, rax, rcx, r8, r9, r10, rdx.
       Actually we can just load them into other regs like:
       - rdx = A
       - rcx = s
       - r8 = q
       - r9 = p
       - r10 = r
    */
    /* Already: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r10=r */

    /* We will need m and n later, keep them in rdi and rsi.
       However, we'll modify rdi and rsi in loops; we can save them in
       callee-saved but plan says no. We can copy them to other caller-saved
       like r11 and rax for later? 
       But those will be used as loop counters. So we need to be careful.
       The plan says use rax as column index and r11 = m & -4.
       That means we need m for both index limit and for pointer increment.
       We can keep m in rdi and use it when needed, but we also need it
       for pointer increment after each row. So we must not clobber rdi.
       Similarly, we need n (rsi) as row counter.
    */

    /* Clear s: vector part */
    movq    %rdi, %rax          /* rax = m */
    movq    %rax, %r11
    andq    $-4, %r11           /* r11 = floor(m/4)*4 */
    xorl    %eax, %eax          /* j = 0 */
    vpxor   %ymm0, %ymm0, %ymm0 /* zero vector for s */
.Lclear_s_vec:
    cmpq    %r11, %rax
    jae     .Lclear_s_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_s_vec
.Lclear_s_scalar:
    cmpq    %rdi, %rax
    jae     .Lclear_s_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_s_scalar
.Lclear_s_done:

    /* Loop over rows: for (i = 0; i < n; i++) */
    xorl    %eax, %eax          /* i = 0 (row index) */
    movq    %rdx, %rbx          /* rbx = A_ptr (current row)   <- using rbx is callee-saved! 
                                   Plan says only caller-saved. Let's fix: 
                                   We can use r11 as row pointer? But r11 holds m& -4.
                                   Better: use r9 as A_ptr? but r9=p.
                                   We can move p to another register.
                                   Actually we have many free: r12-r15 are callee-saved, but we are not 
                                   allowed to use them without saving. The plan said only caller-saved.
                                   So we must stick to that. But we also need many pointers.
                                   Let's reassign:
                                   - rdx = A (fixed)
                                   - rcx = s (fixed)
                                   - r8 = q (fixed)
                                   - r9 = p (fixed)
                                   - r10 = r (fixed)
                                   - rdi = m (fixed)
                                   - rsi = n (fixed)
                                   - rax = loop counter (column, row)
                                   - r11 = m & -4 (but we can recompute if needed)
                                   That leaves no register for row pointer and column pointer.
                                   We need a register for the row pointer and two incrementing ptr.
                                   We might use memory and recompute but that is inefficient.
                                   Let's rethink: We can use rsi (n) but we need it as row counter.
                                   Maybe we save n on stack? But stack is small.
                                   The plan said "Only caller-saved", but we can use r11 for m& -4
                                   and we also have rbx-rbp which are callee-saved, but we must save them.
                                   However, the function requirements allow us to use any registers if we
                                   save/restore callee-saved ones. The plan said "Only caller-saved
                                   registers are used; nothing is saved." But we might need more regs.
                                   Let's just save rbx, rbp, r12-r15 if needed, but that's more code.
                                   Alternatively, we can use the stack as local storage, but that's also fine.
                                   The problem statement doesn't explicitly forbid using callee-saved,
                                   but the plan says not to. But we can deviate if necessary.
                                   Let's modify: use rbx as A_row, rbp as row counter, and keep
                                   rsi as row counter? Actually we need n to know when to stop.
                                   We can decrement n directly.
                                   Let's re-plan and implement properly.
    */

    /* Revised plan: use callee-saved for some, but we must save them.
       I'll keep it simple: we'll move A to rbx, s to r12, q to r13,
       p to r14, r to r15, and save them on entry and restore at end.
       But that is more regs; we can also just use stack.
       To respect the plan and not use callee-saved, we can:
       - Use rdx for A (row pointer, advanced)
       - Use rsi as row counter (decrement)
       - Use r8 as q pointer (advanced)
       - Use r10 as r pointer (advanced)
       - Use rdi as m (constant)
       - Use rcx as s (constant)
       - Use r9 as p (constant)
       - Use rax as column index
       - Use r11 as row*8*m offset? Or we can compute offset each row.

       We can do:
       for each row:
         A_ptr = A + row_index * m * 8
         but that requires multiplication each row.
       Better to maintain a running pointer.

       Let's do this:
       - rdx = A (will be advanced)
       - rsi = n (row counter)
       - rcx = s (constant)
       - r8 = q (will be advanced)
       - r9 = p (constant)
       - r10 = r (will be advanced)
       - rdi = m (constant)
       - rax = column index
       - r11 = m & -4 (vector count)

       For row pointer increment: size of row = 8*m. We can compute 8*m once
       and store in e.g., some free reg? r11 is used. We can use rbx? Not allowed.
       We can use rdx, but we need it for pointer.
       We can compute 8*m into r11 (but r11 already has m & -4, we can recompute).
       Actually r11 = m & -4 can be recomputed later if needed.
       Let's just compute rowstride = 8*m into r11, and later compute vector count.
       Let's do:
       movq %rdi, %r11
       shlq $3, %r11          /* r11 = 8*m = row stride in bytes */
       andq $-4, %rdi? not.
       We also need vector count = (m & -4). We can compute that after we use r11.
       Maybe keep m in rdi, and use a different reg for stride.
       We have many regs: rax, r11, also rdx currently A, but we can use rdx for pointer.
       To keep it simple, let's just do as plan but with explicit register usage.
       I will use rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r10=r, rax=j, r11=vec_count.
       And we'loop over rows:
       .Lrow_loop:
         /* row count in rsi */
         testq %rsi, %rsi
         jz .Ldone

         /* A_ptr = rdx */
         /* compute vector count = r11 (already) */
         /* for this row, we need to clear ymm2 and broadcast r[i] */
         vpxor %ymm2, %ymm2, %ymm2
         vbroadcastsd (%r10), %ymm3   /* r[i] broadcast */

         /* vector part */
         xorl %eax, %eax               /* j = 0 */
         cmpq %r11, %rax
         jae .Lscalar_start
   .Lvec_loop:
         vmovupd (%rdx,%rax,8), %ymm4
         vmovupd (%r9,%rax,8), %ymm5
         vmulpd %ymm5, %ymm4, %ymm5   /* A*p */
         vaddpd %ymm5, %ymm2, %ymm2
         /* s[j] += A*r[i] */
         vmovupd (%rdx,%rax,8), %ymm5
         vmulpd %ymm3, %ymm5, %ymm5
         vmovupd (%rcx,%rax,8), %ymm6
         vaddpd %ymm5, %ymm6, %ymm6
         vmovupd %ymm6, (%rcx,%rax,8)
         addq $4, %rax
         cmpq %r11, %rax
         jb .Lvec_loop

   .Lscalar_start:
         /* reduce ymm2 to scalar (horizontal sum) */
         vxorps %xmm0, %xmm0, %xmm0   /* will accumulate sum */
         vaddpd %ymm2, %ymm0, %ymm0   /* but that adds all 4? no, we need horizontal sum */
         /* We'll use vmovhlps, vperm2f128, etc. Simplest: vextractf128, add, etc. */
         vextractf128 $1, %ymm2, %xmm1
         vaddpd %xmm1, %xmm2, %xmm2
         vhaddpd %xmm2, %xmm2, %xmm2
         vmovapd %xmm2, %xmm0          /* sum is in low 64 bits of xmm0 */
         /* scalar tail */
   .Lscalar_loop:
         cmpq %rdi, %rax
         jae .Lstore_q
         /* scalar dot product and s update */
         movsd (%rdx,%rax,8), %xmm1
         movsd (%r9,%rax,8), %xmm2
         mulsd %xmm2, %xmm1
         addsd %xmm1, %xmm0
         /* s[j] += A*r[i] */
         movsd (%rdx,%rax,8), %xmm1
         mulsd %xmm3, %xmm1
         addsd (%rcx,%rax,8), %xmm1
         movsd %xmm1, (%rcx,%rax,8)
         incq %rax
         jmp .Lscalar_loop

   .Lstore_q:
         movsd %xmm0, (%r8)
         /* advance pointers */
         leaq (%rdx,%r11,1), %rdx    /* A += row stride (8*m) */
         addq $8, %r8
         addq $8, %r10
         decq %rsi
         jmp .Lrow_loop

   .Ldone:
         vzeroupper
         ret
    .size bicg, .-bicg
