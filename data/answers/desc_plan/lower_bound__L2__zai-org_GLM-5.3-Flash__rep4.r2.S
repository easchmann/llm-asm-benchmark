/* lower_bound: SIMD (4-key) binary search with scalar tail.
   void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
   rdi=n rsi=sorted rdx=q rcx=keys r8=idx                                        */

    .text
    .globl lower_bound
    .type  lower_bound, @function
    .p2align 4
lower_bound:
    push %rbx
    push %r12
    push %r13
    push %r14

    mov  %rdi, %r14                 /* r14 = n                          */
    mov  %rcx, %r12                 /* r12 = keys pointer               */
    mov  %r8,  %r13                 /* r13 = idx pointer                */

    mov  %rdx, %rax
    and  $-4, %rax                  /* q & ~3                           */
    lea  (%r12,%rax,8), %rbx        /* end pointer for keys chunks      */

    vpcmpeqq %ymm8, %ymm8, %ymm8    /* ymm8 = all ones                  */
    mov  $1, %rax
    vmovq %rax, %xmm0
    vpbroadcastq %xmm0, %ymm9       /* ymm9 = {1,1,1,1}                 */

    cmp  %r12, %rbx
    je   .Ltailsetup

/* ---------- vector main loop: 4 queries at a time, lockstep ---------- */
.Lchunk:
    vmovdqu (%r12), %ymm0           /* ymm0 = 4 keys                    */
    vpxor  %ymm1, %ymm1, %ymm1      /* ymm1 = lo = 0                    */
    vmovq  %r14, %xmm2
    vpbroadcastq %xmm2, %ymm2       /* ymm2 = hi = n                    */

.Linner:
    vpcmpgtq %ymm1, %ymm2, %ymm6    /* ymm6 = active = (hi > lo)        */
    vtestps %ymm6, %ymm6
    jz      .Lstore                 /* all lanes converged              */

    vpsubq  %ymm1, %ymm2, %ymm10    /* hi - lo (>= 0)                   */
    vpsrlq  $1, %ymm10, %ymm10
    vpaddq  %ymm1, %ymm10, %ymm3    /* ymm3 = mid = lo + (hi-lo)>>1     */

    /* gather sorted[mid] using the 64-bit mid values directly as VSIB
       qword indices (VPGATHERQQ); active mask suppresses converged lanes */
    vpgatherqq %ymm6, (%rsi,%ymm3,8), %ymm5

    vpcmpgtq %ymm5, %ymm0, %ymm7    /* ymm7 = m = (key > sorted[mid])   */
    vpand   %ymm6, %ymm7, %ymm7     /* ignore converged lanes           */

    vpaddq  %ymm9, %ymm3, %ymm11    /* mid + 1                          */
    vpxor   %ymm7, %ymm8, %ymm12    /* ~m                               */
    vpand   %ymm11, %ymm7, %ymm13   /* (mid+1) & m                      */
    vpand   %ymm1, %ymm12, %ymm14   /* lo & ~m                          */
    vpor    %ymm13, %ymm14, %ymm1   /* lo = m ? mid+1 : lo              */

    vpand   %ymm6, %ymm12, %ymm15   /* hmask = active & ~m              */
    vpxor   %ymm15, %ymm8, %ymm10   /* ~hmask                           */
    vpand   %ymm3, %ymm15, %ymm11   /* mid & hmask                      */
    vpand   %ymm2, %ymm10, %ymm12   /* hi & ~hmask                      */
    vpor    %ymm11, %ymm12, %ymm2   /* hi = hmask ? mid : hi            */

    jmp .Linner

.Lstore:
    vmovdqu %ymm1, (%r13)           /* results = final lo               */
    add  $32, %r12
    add  $32, %r13
    cmp  %r12, %rbx
    jne  .Lchunk

.Ltailsetup:
    mov  %rdx, %r11
    and  $3, %r11
    jz   .Ldone

/* ---------- scalar per-key binary search (tail of q & 3) ---------- */
.Ltail:
    mov  (%r12), %rdx               /* key                              */
    xor  %r9d, %r9d                 /* lo = 0                           */
    mov  %r14, %r10                 /* hi = n                           */
.Ltsearch:
    cmp  %r10, %r9
    jge  .Lstore1                   /* lo >= hi -> done                 */
    mov  %r10, %rcx
    sub  %r9, %rcx
    shr  $1, %rcx
    add  %r9, %rcx                  /* mid = lo + (hi-lo)>>1            */
    mov  (%rsi,%rcx,8), %rax        /* sorted[mid]                      */
    cmp  %rax, %rdx                 /* key vs val                       */
    jle  .Lthi                      /* key <= val: hi = mid             */
    lea  1(%rcx), %r9               /* key > val: lo = mid+1            */
    jmp  .Ltsearch
.Lthi:
    mov  %rcx, %r10
    jmp  .Ltsearch
.Lstore1:
    mov  %r9, (%r13)                /* idx = lo                         */
    add  $8, %r12
    add  $8, %r13
    dec  %r11
    jnz  .Ltail

.Ldone:
    vzeroupper
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
