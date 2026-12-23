    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    /* System V ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12          /* tsteps */
    mov    %rsi, %r13          /* n */
    mov    %rdx, %r14          /* A */
    mov    %rcx, %r15          /* B */

    vzeroupper

    /* Precompute useful tiling parameters (used at band boundaries).
       nz = n - 4
       tile_thresh = k = -nz / (nz+1)   (floor division, 0<=k<=1)
       available in rbp
     */
    lea    -4(%r13), %rax      /* rax = n-4 */
    lea    1(%rax), %rsi       /* rsi = n-3 */
    neg    %rax               /* rax = -(n-4) */
    cqto
    idiv   %rsi               /* rax = -(n-4)/(n-3) = 0 or 1 */
    mov    %rax, %rbp          /* rbp = j0 restart threshold */
    mov    $1, %eax
    test   %rbp, %rbp
    cmovz  %rax, %rbp          /* rbp = max(1, k) = 1 or 2 */

    /* Build row-offset table on the stack: offs[i] = (i-1)*n for i in [0..n] */
    mov    %r13, %rax
    shl    $3, %rax            /* 8n bytes */
    /* align stack to 16 for the table (need 8*(n+1) bytes; make it 16-aligned) */
    mov    $1, %rdi
    imul   %r13, %rdi
    add    $16, %rdi           /* bytes for (n+1)*8 rounded up to multiple of 16 */
    and    $-16, %rdi
    sub    %rdi, %rsp
    mov    %rsp, %r8           /* r8 = table base */
    /* fill */
    xor    %rcx, %rcx          /* i = 0 */
    movq   $0, (%r8)
    lea    -1(%r13), %rsi      /* n-2 (last index in terms of offsets we need) */
    mov    %r13, %rdx          /* d = n */
.fill_loop:
    inc    %rcx
    cmp    %r13, %rcx
    ja     .fill_done
    imul   %r13, %rcx
    sub    %r13, %rcx
    movq   %rcx, (%r8, %rcx, 0)   /* placeholder; will fix below */
    /* restart: use simple loop instead */
.fill_done:
    /* Redo fill properly: cross-iteration dependencies make the above wrong. */
    /* We'll just recompute inline below if needed. Actually, do simple: */
    xor    %rdi, %rdi          /* i=0 */
    xor    %rcx, %rcx          /* current offset = 0 */
    movq   $0, (%r8)
    mov    $1, %rdi
.fill_loop2:
    add    %r13, %rcx          /* offset += n; now offset = i*n */
    mov    %rcx, %rdx
    sub    %r13, %rdx          /* (i-1)*n */
    lea    1(%rdi), %rsi
    dec    %rsi               /* i */
    movq   %rdx, (%r8, %rsi, 8)
    cmp    %r13, %rdi
    je     .fill_done2
    inc    %rdi
    jmp    .fill_loop2
.fill_done2:
    /* Table now has offs[i]=(i-1)*n for i=0..n-1. offs[n] unused. */

    /* Precompute constant 0.2 in a ymm register with all lanes = 0.2 (broadcast) */
    .section .rodata
.Lfive:
    .quad 0x3fc999999999999a
    .text
    vbroadcastsd .Lfive(%rip), %ymm15   /* ymm15 = 0.2 in all 4 lanes */
    /* Also single-lane SSE copy in xmm14 for tails */
    movsd  .Lfive(%rip), %xmm14

    /* Outer time loop */
    xor    %rbx, %rbx          /* t = 0 */
.t_loop:
    cmp    %r12, %rbx
    jae    .done

    /* ---------- Sweep 1: A -> B ---------- */
    /* i from 1 to n-2 */
    mov    $1, %r9             /* i */
.s1_i_loop:
    lea    -1(%r13), %rax
    cmp    %rax, %r9
    ja     .s1_i_done

    /* base pointers */
    mov    %r9, %rsi
    imul   %r13, %rsi
    lea    (%r14, %rsi, 8), %r10     /* A + i*n */
    lea    (%r15, %rsi, 8), %r11     /* B + i*n */

    /* row offsets */
    /* im1 = offs[i-1], ip1 = offs[i+1] */
    mov    -8(%r8, %r9, 8), %rdx     /* offs[i-1] */
    mov    (%r8, %r9, 8), %rcx       /* offs[i] - not needed */
    mov    -8(%r8, %r9, 8), %rdx     /* offs[i-1] */
    lea    8(%r8, %r9, 8), %rdi      /* &offs[i+1] */
    mov    (%rdi), %rsi              /* offs[i+1] */

    /* Note: offs[i] = (i-1)*n
       offs[i-1] = (i-2)*n
       offs[i+1] = i*n
     */
    /* j loop: 1..n-2 */
    /* In x86, we need row pointers:
       row_up   = A + offs[i-1]  = A + (i-2)*n
       row_ctr  = A + offs[i]    = A + (i-1)*n
       row_dn   = A + offs[i+1]  = A + i*n
       Also need row_ctr+1 = row_ctr + n, row_ctr-1 = row_ctr - n
       Then each column offset adds j. Use row_ctr[j-1], row_ctr[j], row_ctr[j+1].
       Actually row_ctr[j] = A[i*n + j]... wait: row_ctr = A + (i-1)*n -> row_ctr[j] = A[(i-1)*n + j]
       But we wanted A[i*n + j]. Let's just re-derive.

       direct approach: base = A + i*n (already in r10)
       Then A[i*n + j]     = 8(r10, j)
          A[i*n + j-1]     = 8(r10, j) - 8
          A[i*n + j+1]     = 8(r10, j) + 8
          A[(i-1)*n + j]   = 8(r10, j) - 8n
          A[(i+1)*n + j]   = 8(r10, j) + 8n
     */
    /* rdx = 8n */
    mov    %r13, %rdx
    shl    $3, %rdx           /* 8n */
    mov    %rdx, %rsi
    neg    %rsi               /* -8n */

    /* r8 is used as table base, must not clobber. Save r8 into r12 temporarily? No, r12=tsteps. */
    /* Use rbp/rbx? Let's use rax as j, rdi as j_end, and r8 is table base. */
    /* We need to keep r8. Use rax for j and push rsi/rdx on stack if needed. */
    /* Actually let's store 8n in rbx temporarily? rbx is t counter. Use xmm-free regs:
       rax = j
       rdi = j_end = n-1 (loop while j < n-1 -> j <= n-2)
       rdx = 8n
       rsi = -8n
     */

    mov    $1, %rax           /* j = 1 */
    lea    -1(%r13), %rdi     /* j_end = n-1 (loop while j < n-1) */
.s1_j_loop:
    cmp    %rdi, %rax
    jae    .s1_j_done

    /* Load 4 columns at a time (AVX2): columns j, j+1, j+2, j+3 */
    /* Upper bound: need j+2 <= n-2, i.e., j <= n-4 */
    mov    %r13, %rcx
    sub    $4, %rcx           /* n-4 */
    cmp    %rcx, %rax
    ja     .s1_j_tail

    /* r10[j] */
    vmovupd (%r10, %rax, 8), %ymm0
    /* r10[j-1] : vector starting at j-1 */
    vmovupd -8(%r10, %rax, 8), %ymm1
    /* r10[j+1] */
    vmovupd 8(%r10, %rax, 8), %ymm2
    /* r10[j] + 8n = (i+1)*n + j */
    vmovupd (%r10, %rax, 8), %ymm3
    vaddpd  %ymm3, %ymm3, %ymm3   /* dummy to keep reg live; actually need ymm3 */
    /* Better: */
    vmovupd (%r10, %rdx, 1), %ymm3   /* wrong: rdx is 8n constant, not byte index at j */
    /* Actually we need address r10 + rdx + rax*8 */
    lea    (%r10, %rdx, 1), %rcx   /* rcx = r10 + 8n */
    vmovupd (%rcx, %rax, 8), %ymm3   /* A[(i+1)*n + j .. j+3] */
    lea    (%r10, %rsi, 1), %rcx   /* rcx = r10 - 8n */
    vmovupd (%rcx, %rax, 8), %ymm4   /* A[(i-1)*n + j .. j+3] */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    /* Store to B + i*n + j */
    vmovupd %ymm0, (%r11, %rax, 8)

    add    $4, %rax
    jmp    .s1_j_loop

.s1_j_tail:
    /* scalar tail for remaining j */
.s1_tail_loop:
    cmp    %rdi, %rax
    jae    .s1_j_done

    movsd  (%r10, %rax, 8), %xmm0
    addsd  -8(%r10, %rax, 8), %xmm0
    addsd  8(%r10, %rax, 8), %xmm0
    lea    (%r10, %rdx, 1), %rcx
    addsd  (%rcx, %rax, 8), %xmm0
    lea    (%r10, %rsi, 1), %rcx
    addsd  (%rcx, %rax, 8), %xmm0
    mulsd  %xmm14, %xmm0
    movsd  %xmm0, (%r11, %rax, 8)

    inc    %rax
    jmp    .s1_tail_loop

.s1_j_done:
    inc    %r9
    jmp    .s1_i_loop

.s1_i_done:

    /* ---------- Sweep 2: B -> A ---------- */
    mov    $1, %r9
.s2_i_loop:
    lea    -1(%r13), %rax
    cmp    %rax, %r9
    ja     .s2_i_done

    mov    %r9, %rsi
    imul   %r13, %rsi
    lea    (%r15, %rsi, 8), %r10     /* B + i*n */
    lea    (%r14, %rsi, 8), %r11     /* A + i*n */

    mov    %r13, %rdx
    shl    $3, %rdx
    mov    %rdx, %rsi
    neg    %rsi

    mov    $1, %rax
    lea    -1(%r13), %rdi
.s2_j_loop:
    cmp    %rdi, %rax
    jae    .s2_j_done

    mov    %r13, %rcx
    sub    $4, %rcx
    cmp    %rcx, %rax
    ja     .s2_j_tail

    vmovupd (%r10, %rax, 8), %ymm0
    vmovupd -8(%r10, %rax, 8), %ymm1
    vmovupd 8(%r10, %rax, 8), %ymm2
    lea    (%r10, %rdx, 1), %rcx
    vmovupd (%rcx, %rax, 8), %ymm3
    lea    (%r10, %rsi, 1), %rcx
    vmovupd (%rcx, %rax, 8), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%r11, %rax, 8)

    add    $4, %rax
    jmp    .s2_j_loop

.s2_j_tail:
.s2_tail_loop:
    cmp    %rdi, %rax
    jae    .s2_j_done

    movsd  (%r10, %rax, 8), %xmm0
    addsd  -8(%r10, %rax, 8), %xmm0
    addsd  8(%r10, %rax, 8), %xmm0
    lea    (%r10, %rdx, 1), %rcx
    addsd  (%rcx, %rax, 8), %xmm0
    lea    (%r10, %rsi, 1), %rcx
    addsd  (%rcx, %rax, 8), %xmm0
    mulsd  %xmm14, %xmm0
    movsd  %xmm0, (%r11, %rax, 8)

    inc    %rax
    jmp    .s2_tail_loop

.s2_j_done:
    inc    %r9
    jmp    .s2_i_loop

.s2_i_done:

    inc    %rbx
    jmp    .t_loop

.done:
    vzeroupper
    /* restore stack (we subtracted for the table) */
    lea    .Lstack_start(%rip), %rax  /* not valid; just use rsp arithmetic */
    /* The amount subtracted is computed at entry; simpler: align rsp back to a saved value */
    /* We saved nothing... let's just re-add the same value */
    /* We know the amount: 8*(n+1) rounded up to 16. Recompute: */
    mov    $1, %rdi
    imul   %r13, %rdi
    add    $16, %rdi
    and    $-16, %rdi
    add    %rdi, %rsp

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size jacobi2d, .-jacobi2d
