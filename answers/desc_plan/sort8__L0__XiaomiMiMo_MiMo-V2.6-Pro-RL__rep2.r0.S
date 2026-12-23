/* void sort8(long n, long *a);   Void* 'sort8' sorts each 8-element block in place.*/

    .text
    .p2align 6
    .globl sort8
    .type sort8,@function
sort8:
    /* rdi = n, rsi = a (both preserved)                                   */
    cmp     $8, %rdi                /* if (n < 8) nothing to do            */
    jl      .Lret

    vmovdqa %ymm5, %ymm5            /* (keep as-is; zero made below)       */
    vpxor   %ymm5, %ymm5, %ymm5     /* ymm5 := 0 forever (lane paspad)     */

    /* end = a + 8*(n & ~7) in rdx; p = a in rax                            */
    mov     %rdi, %rdx
    and     $-8, %rdx
    lea     (%rsi,%rdx,8), %rdx
    mov     %rsi, %rax

    .p2align 4
.Lblock:
    /* ymm0 = A = v[0..3], ymm1 = B = v[4..7]                             */
    vmovdqu   (%rax), %ymm0
    vmovdqu 32(%rax), %ymm1

    /* ---- NET[0] = (0,1) : class S on A lanes 0,1 --------------------- */
    vpermq  $0xE1, %ymm0, %ymm2         /* T = swap lanes 0,1            */
    vpcmpgtq %ymm2, %ymm0, %ymm3        /* M = V > T  (lane 0 is dec)    */
    vpermq  $0xE0, %ymm3, %ymm3         /* M lane 1 := M lane 0          */
    vpxor   %ymm2, %ymm0, %ymm2         /* D = V ^ T                     */
    vpand   %ymm2, %ymm3, %ymm3         /* G = dec & D                   */
    vpxor   %ymm3, %ymm0, %ymm0         /* V ^= G  (conditional swap)    */

    /* ---- NET[1] = (2,3) : class S on A lanes 2,3 --------------------- */
    vpermq  $0xB4, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpermq  $0xA4, %ymm3, %ymm3
    vpxor   %ymm2, %ymm0, %ymm2
    vpand   %ymm2, %ymm3, %ymm3
    vpxor   %ymm3, %ymm0, %ymm0

    /* ---- NET[2] = (4,5) : class S on B lanes 0,1 --------------------- */
    vpermq  $0xE1, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpermq  $0xE0, %ymm3, %ymm3
    vpxor   %ymm2, %ymm1, %ymm2
    vpand   %ymm2, %ymm3, %ymm3
    vpxor   %ymm3, %ymm1, %ymm1

    /* ---- NET[3] = (6,7) : class S on B lanes 2,3 --------------------- */
    vpermq  $0xB4, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpermq  $0xA4, %ymm3, %ymm3
    vpxor   %ymm2, %ymm1, %ymm2
    vpand   %ymm2, %ymm3, %ymm3
    vpxor   %ymm3, %ymm1, %ymm1

    /* ---- NET[4] = (0,2) : class S on A lanes 0,2 --------------------- */
    vpermq  $0xC6, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpermq  $0xC4, %ymm3, %ymm3
    vpxor   %ymm2, %ymm0, %ymm2
    vpand   %ymm2, %ymm3, %ymm3
    vpxor   %ymm3, %ymm0, %ymm0

    /* ---- NET[5] = (1,3) : class S on A lanes 1,3 --------------------- */
    vpermq  $0x6C, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpermq  $0x64, %ymm3, %ymm3
    vpxor   %ymm2, %ymm0, %ymm2
    vpand   %ymm2, %ymm3, %ymm3
    vpxor   %ymm3, %ymm0, %ymm0

    /* ---- NET[6] = (4,6) : class S on B lanes 0,2 --------------------- */
    vpermq  $0xC6, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpermq  $0xC4, %ymm3, %ymm3
    vpxor   %ymm2, %ymm1, %ymm2
    vpand   %ymm2, %ymm3, %ymm3
    vpxor   %ymm3, %ymm1, %ymm1

    /* ---- NET[7] = (5,7) : class S on B lanes 1,3 --------------------- */
    vpermq  $0x6C, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpermq  $0x64, %ymm3, %ymm3
    vpxor   %ymm2, %ymm1, %ymm2
    vpand   %ymm2, %ymm3, %ymm3
    vpxor   %ymm3, %ymm1, %ymm1

    /* ---- NET[8] = (1,2) : class S on A lanes 1,2 --------------------- */
    vpermq  $0xD8, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpermq  $0xD4, %ymm3, %ymm3
    vpxor   %ymm2, %ymm0, %ymm2
    vpand   %ymm2, %ymm3, %ymm3
    vpxor   %ymm3, %ymm0, %ymm0

    /* ---- NET[9] = (5,6) : class S on B lanes 1,2 --------------------- */
    vpermq  $0xD8, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpermq  $0xD4, %ymm3, %ymm3
    vpxor   %ymm2, %ymm1, %ymm2
    vpand   %ymm2, %ymm3, %ymm3
    vpxor   %ymm3, %ymm1, %ymm1

    /* ---- NET[10..13] = (0,4),(3,7),(1,5),(2,6) : class X ------------- */
    /* one lane-wise conditional swap of A and B (all four disjoint,     */
    /* same lane index); D = A ^ B, M = A > B, G = M & D, A ^= G, B ^= G */
    vpxor     %ymm1, %ymm0, %ymm2       /* D = A ^ B                     */
    vpcmpgtq  %ymm1, %ymm0, %ymm3       /* M = A > B (signed)            */
    vpand     %ymm2, %ymm3, %ymm3       /* G = M & D                     */
    vpxor     %ymm3, %ymm0, %ymm0       /* A = min(A,B)                  */
    vpxor     %ymm3, %ymm1, %ymm1       /* B = max(A,B)                  */

/* helper: mis-aligned cross comparator (A[p] with B[q]):
   U  = vpermq(B, DUP q->p)    ; U[p] = B[q]
   M  = A > U                  ; lane p = decision
   D  = A ^ U                  ; lane p = delta
   G  = M & D
   G  = G kept only at lane p (vpblendd vs zero)
   A ^= G                      ; A[p] = min
   G' = vpermq(G, SHIFT p->q)  ; G'[q] = G[p]
   B ^= G'                     ; B[q] = max                                      */

    /* ---- NET[14] = (1,4) : p = 1, q = 0 ------------------------------ */
    vpermq   $0xE0, %ymm1, %ymm2        /* U: lane1 := B lane0          */
    vpcmpgtq %ymm2, %ymm0, %ymm3        /* M = A > U                    */
    vpxor    %ymm2, %ymm0, %ymm4        /* D = A ^ U                    */
    vpand    %ymm4, %ymm3, %ymm3        /* G = M & D                    */
    vpblendd $0x02, %ymm3, %ymm5, %ymm4 /* keep lane 1 only (else 0)   */
    vpxor    %ymm4, %ymm0, %ymm0        /* A[1] = min                   */
    vpermq   $0x01, %ymm4, %ymm2        /* move delta to lane 0        */
    vpxor    %ymm2, %ymm1, %ymm1        /* B[0] = max                   */

    /* ---- NET[15] = (3,6) : p = 3, q = 2 ------------------------------ */
    vpermq   $0xA4, %ymm1, %ymm2        /* U: lane3 := B lane2          */
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor    %ymm2, %ymm0, %ymm4
    vpand    %ymm4, %ymm3, %ymm3
    vpblendd $0x08, %ymm3, %ymm5, %ymm4
    vpxor    %ymm4, %ymm0, %ymm0        /* A[3] = min                   */
    vpermq   $0xBA, %ymm4, %ymm2        /* delta -> lane 2             */
    vpxor    %ymm2, %ymm1, %ymm1        /* B[2] = max                   */

    /* ---- NET[16] = (2,4) : p = 2, q = 0 ------------------------------ */
    vpermq   $0xC4, %ymm1, %ymm2        /* U: lane2 := B lane0          */
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor    %ymm2, %ymm0, %ymm4
    vpand    %ymm4, %ymm3, %ymm3
    vpblendd $0x04, %ymm3, %ymm5, %ymm4
    vpxor    %ymm4, %ymm0, %ymm0        /* A[2] = min                   */
    vpermq   $0x02, %ymm4, %ymm2        /* delta -> lane 0             */
    vpxor    %ymm2, %ymm1, %ymm1        /* B[0] = max                   */

    /* ---- NET[17] = (3,5) : p = 3, q = 1 ------------------------------ */
    vpermq   $0x64, %ymm1, %ymm2        /* U: lane3 := B lane1          */
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor    %ymm2, %ymm0, %ymm4
    vpand    %ymm4, %ymm3, %ymm3
    vpblendd $0x08, %ymm3, %ymm5, %ymm4
    vpxor    %ymm4, %ymm0, %ymm0        /* A[3] = min                   */
    vpermq   $0x5D, %ymm4, %ymm2        /* delta -> lane 1             */
    vpxor    %ymm2, %ymm1, %ymm1        /* B[1] = max                   */

    /* ---- NET[18] = (3,4) : p = 3, q = 0 ------------------------------ */
    vpermq   $0x24, %ymm1, %ymm2        /* U: lane3 := B lane0          */
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor    %ymm2, %ymm0, %ymm4
    vpand    %ymm4, %ymm3, %ymm3
    vpblendd $0x08, %ymm3, %ymm5, %ymm4
    vpxor    %ymm4, %ymm0, %ymm0        /* A[3] = min                   */
    vpermq   $0x03, %ymm4, %ymm2        /* delta -> lane 0             */
    vpxor    %ymm2, %ymm1, %ymm1        /* B[0] = max                   */

    /* store back                                                            */
    vmovdqu %ymm0,   (%rax)
    vmovdqu %ymm1, 32(%rax)

    add    $64, %rax
    cmp    %rdx, %rax
    jne    .Lblock

    /* any trailing elements (only when n is not a multiple of 8,          */
    /* outside the stated contract): sort the last r = n & 7 elements      */
    /* (the full blocks are already handled, and the tail is at rdx).      */
    mov     %rdi, %rcx
    and     $7, %rcx
    jz      .Ldone
    /* rbx not preserved? we use only caller-saved registers                */
    mov     %rdx, %r11                  /* base of tail                    */
    /* simple in-bounds insertion sort of the r elements                    */
    mov     %rcx, %r8
.Lout:
    dec     %r8
    jz      .Ldone
    mov     %rsi, %r10
    add     %rdi, %r10                  /* unused; keep simple             */
    xor     %r9, %r9
.Lins:
    inc     %r9
    cmp     %r8, %r9
    jg      .Lout
    lea     (%r11,%r9,8), %r10
.Lins_move:
    mov     -8(%r10), %rcx
    mov     (%r10), %rdx2? /* placeholder */
    .Ldone:
.Lret:
    vzeroupper
    ret
    .size sort8,.-sort8

    .section .note.GNU-stack,"",@progbits
