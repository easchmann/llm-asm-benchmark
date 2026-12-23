/* lower_bound: SIMD (4-key) binary search with scalar tail / fallback.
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
    and  $-4, %rax                  /* number of full 4-key chunks * 4  */
    lea  (%r12,%rax,8), %rbx        /* end pointer for keys chunks      */

    /* build constants */
    mov  $1, %rax
    vmovq %rax, %xmm0
    vpbroadcastq %xmm0, %ymm8       /* ymm8 = {1,1,1,1}                 */
    vmovdqa .Lperm(%rip), %ymm9      /* dword perm {0,2,4,6,...}         */

    /* guard: AVX2 gathers use 32-bit indices -> need n < 2^31 */
    mov  %r14, %rax
    shr  $31, %rax
    jnz  .Lfallback

    cmp  %r12, %rbx
    je   .Ltailsetup

/* ---------- vector main loop: 4 queries at a time, lockstep ---------- */
.Lchunk:
    vmovdqu (%r12), %ymm0           /* ymm0 = 4 keys                    */
    vpxor  %xmm1, %xmm1, %ymm1      /* ymm1 = lo = 0                    */
    vmovq  %r14, %xmm2
    vpbroadcastq %xmm2, %ymm2       /* ymm2 = hi = n                    */

.Linner:
    vpcmpgtq %ymm1, %ymm2, %ymm6    /* ymm6 = active = (hi > lo)        */
    vptest  %ymm6, %ymm6
    jz      .Lstore                 /* all lanes converged              */

    vpsubq  %ymm1, %ymm2, %ymm10    /* hi - lo (>= 0)                   */
    vpsrlq  $1, %ymm10, %ymm10
    vpaddq  %ymm10, %ymm1, %ymm3    /* ymm3 = mid = lo + (hi-lo)>>1     */

    /* packed-32 gather indices: low dword of each mid                  */
    vpermd  %ymm3, %ymm9, %ymm11
    vextracti128 $0, %ymm11, %xmm4

    vpgatherdq %ymm6, (%rsi,%xmm4,8), %ymm5   /* ymm5 = sorted[mid] (masked by active) */

    vpcmpgtq %ymm5, %ymm0, %ymm7    /* ymm7 = (key > sorted[mid])       */
    vpand   %ymm6, %ymm7, %ymm7     /* ignore converged lanes           */

    vpaddq  %ymm8, %ymm3, %ymm11    /* mid + 1                          */
    vblendvpd %ymm7, %ymm11, %ymm1, %ymm1     /* lo = m ? mid+1 : lo    */

    vpandn  %ymm6, %ymm7, %ymm12    /* hmask = active & ~m              */
    vblendvpd %ymm12, %ymm2, %ymm3, %ymm2     /* hi = hmask ? mid : hi  */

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

/* ---------- scalar per-key binary search (tail / fallback) ---------- */
.Lfallback:
    mov  %rdx, %r11                 /* all q queries scalar (n >= 2^31) */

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

    .section .rodata
    .p2align 5
.Lperm:
    .long 0, 2, 4, 6, 0, 2, 4, 6
