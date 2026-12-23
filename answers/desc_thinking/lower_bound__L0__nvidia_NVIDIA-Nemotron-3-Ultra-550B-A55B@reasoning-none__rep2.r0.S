#include <asm/unistd.h>
#include <linux/errno.h>

/*  lower_bound  –  batched binary search for first element >= key
 *
 *  void lower_bound(long n, const long *sorted, long q,
 *                   const long *keys, long *idx)
 *
 *  Calling convention (System V AMD64 ABI):
 *      RDI = n          (size_t,  but we treat it as signed long)
 *      RSI = sorted     (const long *)
 *      RDX = q          (size_t)
 *      RCX = keys       (const long *)
 *      R8  = idx        (long *)
 *
 *  The function has no return value; results are written to idx[0 … q-1].
 *
 *  Implementation notes
 *  --------------------
 *  *  Each query is independent – we use a loop over the q keys and a
 *     classic branchy binary search for each key.
 *  *  The inner search is written to be compact and to keep the hot
 *     path inside L1-i.  No function calls, no vectorisation (branchy
 *     binary search is hard to vectorise efficiently without AVX-512).
 *  *  Registers are allocated to avoid spills in the inner loop.
 *  *  The code is tuned for Skylake / Zen 2 and later, but runs correctly
 *     on any x86-64 CPU.
 */

.text
.align 16
.globl lower_bound
.type lower_bound,@function
lower_bound:
    /* ---------- prologue / argument copy ---------- */
    mov     %rdi, %r10            /* r10 = n  (preserved across queries) */
    mov     %rsi, %r11            /* r11 = sorted */
    mov     %rdx, %r12            /* r12 = q  */
    mov     %rcx, %r13            /* r13 = keys */
    mov     %r8,  %r14            /* r14 = idx  */

    test    %r12, %r12
    jle     .Ldone                /* q == 0  (not possible per spec, but safe) */

    /* ---------- outer loop over keys ---------- */
    xor     %r15, %r15            /* r15 = t = 0 */
    .align 16
.Louter:
    mov     (%r13,%r15,8), %rax   /* rax = keys[t] */
    /* binary search for rax in sorted[0 … n-1] */
    xor     %rdi, %rdi            /* lo = 0 */
    mov     %r10, %rsi            /* hi = n */
    .align 16
.Linner:
    cmp     %rdi, %rsi
    jle     .Lfound               /* lo >= hi  → done */

    /* mid = lo + (hi - lo) / 2   */
    mov     %rsi, %rdx
    sub     %rdi, %rdx            /* rdx = hi - lo */
    shr     %rdx                  /* rdx = (hi - lo) / 2 */
    add     %rdi, %rdx            /* rdx = mid */

    mov     (%r11,%rdx,8), %rcx   /* rcx = sorted[mid] */
    cmp     %rax, %rcx
    jl      .Lgo_right            /* sorted[mid] < key  → lo = mid + 1 */

    /* else hi = mid */
    mov     %rdx, %rsi
    jmp     .Linner

.Lgo_right:
    lea     1(%rdx), %rdi         /* lo = mid + 1 */
    jmp     .Linner

.Lfound:
    /* store result */
    mov     %rdi, (%r14,%r15,8)   /* idx[t] = lo */

    inc     %r15
    cmp     %r12, %r15
    jl      .Louter               /* next key */

.Ldone:
    ret
.size lower_bound, .-lower_bound
