/* lower_bound - AVX2 four-lane lockstep binary search (GNU as, AT&T, SysV x86-64).

   void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
   System V: n = rdi, sorted = rsi, q = rdx, keys = rcx, idx = r8.

   Each 64-bit lane runs the exact scalar algorithm:
     lo = 0; hi = n;
     while (lo < hi) {
         mid = lo + (hi - lo) / 2;
         if (sorted[mid] < key) lo = mid + 1; else hi = mid;
     }
   Lanes finish early and freeze (diff becomes 0, so they go inactive and their
   updates are suppressed), so every lane result is bit-for-bit identical to
   the scalar reference. Four queries are processed in lockstep per group. */

    .text
    .p2align 4
    .globl lower_bound
    .type  lower_bound, @function

/* Register map:
   rdi = n (kept)          rsi = sorted base (kept, gather base)
   rbx = q & 3 (callee-saved, pushed/popped)
   rcx = keys cursor (+32 per group), r8 = idx cursor (+32 per group)
   rdx = full-group countdown, rax = scratch, r11d = mode flag (0 full, 1 tail)
   ymm1 = lo4   ymm2 = hi4   ymm3 = key4   ymm4 = mid4   ymm5 = val4
   ymm6 = active ymm7 = update mask ymm8 = ones ymm9 = zero
   ymm10 = tail validity mask, ymm11 = lane-index constant
   xmm12/13/14 = temps for the split 128-bit gathers */

lower_bound:
    push %rbx
    mov  %rdx, %rbx                 /* rbx = q */
    mov  %rbx, %rax
    shr  $2, %rax
    mov  %rax, %rdx                 /* rdx = full groups = q >> 2 */
    and  $3, %rbx                   /* rbx = tail = q & 3 */
    mov  $1, %rax
    vmovq %rax, %xmm0
    vpbroadcastq %xmm0, %ymm8       /* ymm8 = {1,1,1,1} (for mid+1) */
    vpxor %ymm9, %ymm9, %ymm9       /* ymm9 = {0,0,0,0} */
    xor  %r11d, %r11d               /* full-group mode */

    test %rdx, %rdx
    jz   .Ltailcheck

.Lfull:
    xor  %r11d, %r11d
    vmovdqu (%rcx), %ymm3           /* key4 = keys[t..t+3] */
    vpxor %ymm1, %ymm1, %ymm1       /* lo4 = 0 */
    vmovq %rdi, %xmm0
    vpbroadcastq %xmm0, %ymm2       /* hi4 = n */

/* Shared lockstep search loop (also entered from the tail group). */
.Lsearch:
    vpsubq %ymm1, %ymm2, %ymm0      /* diff4 = hi4 - lo4 (>= 0 per invariant) */
    vpcmpgtq %ymm9, %ymm0, %ymm6    /* active4 = (diff4 > 0), i.e. lo < hi */
    vpmovmskb %ymm6, %eax
    test %eax, %eax
    jz   .Ldone                     /* all lanes finished */
    vpsrlq $1, %ymm0, %ymm0         /* diff4 / 2 (exact: diff4 >= 0) */
    vpaddq %ymm1, %ymm0, %ymm4      /* mid4 = lo4 + (hi4 - lo4) / 2 */
    vextracti128 $1, %ymm4, %xmm13  /* high mids for lanes 2,3 */
    vextracti128 $1, %ymm6, %xmm14  /* high active mask for lanes 2,3 */
    /* VPGATHERQQ exists only in 128-bit form, so the gather is split into
       two half-size gathers; the mask register is ymm6 (low) / xmm14 (high),
       whose per-qword sign bits select exactly the active lanes. Inactive
       lanes perform no memory access, guaranteeing safe termination. */
    vpgatherqq %xmm6, (%rsi,%xmm4,8), %xmm5      /* val4[0..1] = sorted[mid] */
    vpgatherqq %xmm14, (%rsi,%xmm13,8), %xmm12   /* val4[2..3] = sorted[mid] */
    vinserti128 $1, %xmm12, %ymm5, %ymm5         /* reassemble val4 */
    vpcmpgtq %ymm5, %ymm3, %ymm7    /* (key4 > val4) i.e. sorted[mid] < key */
    vpand %ymm6, %ymm7, %ymm7       /* gate with active: frozen lanes freeze */
    vpaddq %ymm8, %ymm4, %ymm0      /* mid4 + 1 */
    vpblendvb %ymm7, %ymm0, %ymm1, %ymm1  /* lo4 = m ? mid+1 : lo4 */
    vpblendvb %ymm7, %ymm2, %ymm4, %ymm2  /* hi4 = m ? hi4 : mid4 */
    jmp  .Lsearch

.Ldone:
    test %r11d, %r11d
    jnz  .Ltailstore
    vmovdqu %ymm1, (%r8)            /* store all four results */
    add  $32, %rcx
    add  $32, %r8
    dec  %rdx
    jnz  .Lfull

.Ltailcheck:
    test %rbx, %rbx                 /* q % 4 leftovers (1..3), else skip */
    jz   .Lout

.Ltail:
    vmovq %rbx, %xmm0
    vpbroadcastq %xmm0, %ymm0       /* broadcast tail count */
    vmovdqu .Llidx(%rip), %ymm11    /* lane indices {0,1,2,3} */
    vpcmpgtq %ymm11, %ymm0, %ymm10  /* M: lane i valid iff tail > i */
    vpmaskmovq (%rcx), %ymm10, %ymm3    /* masked key load (reads keys[q-1] at most) */
    vpxor %ymm1, %ymm1, %ymm1           /* lo4 = 0 */
    vmovq %rdi, %xmm0
    vpbroadcastq %xmm0, %ymm0           /* broadcast n */
    vpxor %ymm2, %ymm2, %ymm2
    vpblendvb %ymm10, %ymm0, %ymm2, %ymm2 /* hi4 = valid ? n : 0 (invalid lanes frozen) */
    mov  $1, %r11d
    jmp  .Lsearch

.Ltailstore:
    vpmaskmovq %ymm1, %ymm10, (%r8)     /* masked store (writes idx[q-1] at most) */

.Lout:
    vzeroupper
    pop  %rbx
    ret

    .size lower_bound, . - lower_bound

/* 32-byte constant: per-lane indices used to build the tail validity mask. */
    .section .rodata
    .p2align 5
.Llidx:
    .quad 0, 1, 2, 3

    .section .note.GNU-stack, "", @progbits
